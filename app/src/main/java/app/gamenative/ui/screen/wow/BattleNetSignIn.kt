package app.gamenative.ui.screen.wow

import java.io.File
import timber.log.Timber
import android.util.Base64
import android.content.Context
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.Job
import kotlinx.coroutines.job
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.Modifier
import kotlinx.coroutines.Dispatchers
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.platform.LocalSoftwareKeyboardController

import app.gamenative.R
import app.gamenative.Crypto
import app.gamenative.SessionCleanupJob
import app.gamenative.wow.LoginVault
import app.gamenative.ui.screen.wow.auth.BattleNetBrowserLogin
import app.gamenative.wow.product.WowProduct
import app.gamenative.wow.ui.theme.ForeverGoTheme
import app.gamenative.wow.ui.components.FwField
import app.gamenative.wow.ui.components.FwIcons
import app.gamenative.wow.ui.components.FwDialog


object BattleNetSignIn {
    data class Login(val email: String, val password: String)

    /** The one watcher of the last login.txt written. While there is one, that file belongs to a start of this process. */
    @Volatile
    private var watcher: Job? = null

    val isHandingOver get() = watcher != null

    fun load(context: Context): Login? {
        migrateLegacy(context)
        return try {
            LoginVault(context).load()?.let { (email, password) -> Login(email, password) }
        } catch (e: Exception) {
            Timber.w(e, "Saved Battle.net login unreadable, clearing it")
            forget(context)
            null
        }
    }

    /** Returns false (and logs why) when the device's keystore refuses; the app keeps running. */
    fun save(context: Context, login: Login): Boolean = try {
        LoginVault(context).save(login.email, login.password)
        prefs(context).edit().clear().commit()
        true
    } catch (e: Exception) {
        Timber.e(e, "Couldn't save the Battle.net login")
        false
    }

    fun forget(context: Context) {
        LoginVault(context).clear()
        prefs(context).edit().clear().commit()
    }

    /** Moves a login saved by the original app (plain-text email, AES-CBC password) into the vault. */
    private fun migrateLegacy(context: Context) {
        val prefs = prefs(context)
        val email = prefs.getString(KEY_EMAIL, null) ?: return
        val sealed = prefs.getString(KEY_PASSWORD, null)
        runCatching { sealed?.let { String(Crypto.decrypt(Base64.decode(it, Base64.NO_WRAP))) } }
            .getOrNull()
            ?.let { LoginVault(context).save(email, it) }
        prefs.edit().clear().commit()
    }

    /**
     * Right before the game starts: login.txt with the saved login for password login. Browser sign-in gets none,
     * since even an empty one selects the password path instead of the launcher session.
     */
    fun stageLogin(context: Context, gameRoot: File, product: WowProduct) {
        if (BattleNetBrowserLogin.enabled(context)) return removeLoginFile(context, gameRoot)
        load(context)?.let { writeLoginFile(context, gameRoot, product, it) }
    }

    /** Also starts its watcher, which replaces an earlier attempt's, so that one can't wipe this file. */
    @Synchronized
    fun writeLoginFile(context: Context, gameRoot: File, product: WowProduct, login: Login) {
        removeLoginFile(context, gameRoot)
        val file = loginFile(gameRoot, product)
        watcher = startLoginWatcher(context.applicationContext, gameRoot, product)
        // Both before the file is there: from its first byte on, Android can end the app and the job still finds it.
        remember(context, written(context) + file.path)
        SessionCleanupJob.onSessionStarted(context)
        try {
            file.parentFile?.mkdirs()
            // Keeps the media scanner out of this folder, so only the game reads login.txt.
            File(file.parentFile, ".nomedia").takeUnless { it.exists() }?.createNewFile()
            file.delete()
            file.createNewFile()
            // Owner-only where the filesystem honours it (shared storage usually doesn't).
            file.setReadable(false, false)
            file.setReadable(true, true)
            file.setWritable(false, false)
            file.setWritable(true, true)
            file.writeText("${login.email}\n${login.password}\n")
        } catch (e: Exception) {
            Timber.e(e, "Failed to write login.txt")
        }
    }

    /** Wipes login.txt from every product folder, since a shared install can hold more than one, and stops its watcher. */
    @Synchronized
    fun removeLoginFile(context: Context, gameRoot: File) {
        watcher?.cancel()
        watcher = null
        WowProduct.entries.forEach { wipe(loginFile(gameRoot, it)) }
        wipeWritten(context)
    }

    /** For [SessionCleanupJob]: wipes what an ended process left, and nothing else. True if it has to look again. */
    @Synchronized
    fun wipeLeftLoginFile(context: Context) = isHandingOver || wipeWritten(context)

    /** Wipes every login.txt this app wrote that is still there, whatever the game folder is now. True if one wouldn't go. */
    private fun wipeWritten(context: Context): Boolean {
        val files = written(context).map(::File)
        if (files.isEmpty()) return false

        files.forEach(::wipe)
        // A card that isn't in the phone right now still holds its file, so that one stays on the list.
        remember(context, files.filter { it.exists() || it.parentFile?.exists() != true }.map { it.path }.toSet())
        return files.any { it.exists() }
    }

    private fun wipe(file: File) {
        if (!file.exists()) return
        // A full or failing disk must not keep the file from being deleted.
        runCatching { file.writeBytes(ByteArray(file.length().coerceAtMost(4096).toInt())) }
        if (!file.delete()) Timber.w("Couldn't delete login.txt")
    }

    private fun loginFile(gameRoot: File, product: WowProduct) = File(File(gameRoot, product.flavorDir), "login.txt")

    private fun written(context: Context) = filePrefs(context).getStringSet(KEY_WRITTEN, null).orEmpty()

    private fun remember(context: Context, paths: Set<String>) {
        filePrefs(context).edit().putStringSet(KEY_WRITTEN, paths).commit()
    }

    /**
     * Wipes login.txt once the login has gone through: a large Hotfix.log means the client is past login.
     * Leaving the game wipes it too, [lifetimeMs] is the last resort, and [SessionCleanupJob] wipes it if the app is ended
     * first. It can't go sooner, because the game goes back to the file after the first read, and with an authenticator that can be long after start-up
     * (#57: wiping it 20 s after the first read ended in BLZ51914400 once the code was typed).
     */
    private fun startLoginWatcher(context: Context, gameRoot: File, product: WowProduct) = CoroutineScope(Dispatchers.IO).launch {
        val hotfixLog = File(File(gameRoot, product.flavorDir), "Logs/Hotfix.log")
        hotfixLog.delete()
        val deadline = System.currentTimeMillis() + lifetimeMs
        while (System.currentTimeMillis() < deadline) {
            delay(1000L)
            if (hotfixLog.exists() && hotfixLog.length() > 50_000L) break
        }
        expire(context, coroutineContext.job, gameRoot)
    }

    /** Only while [job] is still the watcher: a later attempt's file is that attempt's to wipe. */
    @Synchronized
    private fun expire(context: Context, job: Job, gameRoot: File) {
        if (watcher === job) removeLoginFile(context, gameRoot)
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Only the paths of login.txt, apart from [prefs], which a new login clears. */
    private fun filePrefs(context: Context) = context.getSharedPreferences("battle_net_login_file", Context.MODE_PRIVATE)

    private const val PREFS = "battle_net_login"
    private const val KEY_WRITTEN = "written"
    private const val KEY_EMAIL = "email"
    private const val KEY_PASSWORD = "password"
    // A fresh install's first start streams game data and plays the intro before the login screen, which
    // can take over three minutes (found on device by upstream).
    internal var lifetimeMs = 600_000L
}

@Composable
fun BattleNetCredentialDialog(
    onDismiss: () -> Unit,
    onConfirm: (BattleNetSignIn.Login) -> Unit,
) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    val emailFocus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) {
        delay(DIALOG_SETTLE_MS)
        emailFocus.requestFocus()
        keyboard?.show()
    }
    ForeverGoTheme {
        FwDialog(
            title = stringResource(R.string.fw_battle_net_login),
            message = stringResource(R.string.fw_saved_encrypted_on_this_device_wow_will),
            confirm = stringResource(R.string.fw_save),
            onConfirm = { onConfirm(BattleNetSignIn.Login(email.trim(), password)) },
            onDismiss = onDismiss,
            wide = true,
            confirmEnabled = email.isNotBlank() && password.isNotEmpty(),
            secure = true,
        ) {
            FwField(
                value = email,
                onValueChange = { email = it },
                placeholder = stringResource(R.string.fw_email),
                modifier = Modifier.fillMaxWidth().focusRequester(emailFocus),
                leading = FwIcons.Account,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next),
            )

            FwField(
                value = password,
                onValueChange = { password = it },
                placeholder = stringResource(R.string.fw_password),
                modifier = Modifier.fillMaxWidth(),
                leading = FwIcons.Lock,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                visualTransformation = PasswordVisualTransformation(),
            )
        }
    }
}

private const val DIALOG_SETTLE_MS = 300L
