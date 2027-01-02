Beta 6.1 adds a way to heal friends from your spell buttons, an action camera, and an app for mainland China. ForeverGo plays World of Warcraft: Forever with touch controls on Android.

## Which file do I need?

- **Everyone outside mainland China:** `ForeverGo-v0.0.1-beta.6.1+601.apk`. If you already have ForeverGo, update it in **Settings → App**.
- **Mainland China accounts only:** `Mainland-China-ForeverGo-v0.0.1-beta.6.1-cn+135.apk`. It installs as its own app, **ForeverGo (CN)**.

**Your China account can be banned.** NetEase has not approved ForeverGo. Only use an account you can afford to lose.

## New: Heal mode

Hold a heal on your buttons, let go and choose **Heal mode**. From then on, a tap on that button opens an arch with your group around it: health, incoming heals and debuffs. Tap a friend to heal them; your target stays the same. Size and place are in the ForeverGo settings.

## New: Action camera

See your character from over the shoulder. The camera can turn to your target, move closer in a fight and go calmer indoors. It is off until you turn it on under **Camera** in the ForeverGo settings, where **Quick setup** has three ready choices.

## New: ForeverGo (CN)

Sign-in, download and updates for mainland China accounts, with the game controls in Simplified Chinese. [EternalWangDev](https://github.com/EternalWangDev) made this in [#59](https://github.com/racha/ForeverGo/pull/59), [#60](https://github.com/racha/ForeverGo/pull/60) and [#65](https://github.com/racha/ForeverGo/pull/65).

**Coming from the China test app (268)?** The new app can't read a game in the old app's **App storage**, and uninstalling the old app deletes that game. So do this first:

1. In the old app, open **Settings → Storage** and copy the game to shared storage. You need free space for a second copy.
2. Install the new app, allow file access and check that it finds the game.
3. Sign in again and start the game once. Then uninstall the old app.

## New: ForeverGo Fishing

Fishing is now an addon that comes with the app. Turn on **Fishing** in **Settings → Controls → Extra modes**; if you used Fishing mode before, it is already on. With it on, going into Portrait mode asks whether you want to fish. Say yes to put on your pole, hat and other fishing gear, then cast with the main button. There are buttons for lures and food, and a list of what you caught.

## Also new

- **Faster on Snapdragon 8 Elite and 8 Elite Gen 5:** **Share copied buffers** is on by default with the built-in driver. If objects flicker or are missing, set it to **Off** in **Settings → Graphics → Driver → Fine tuning**.
- **ForeverGo settings in the game:** seven groups in the game's own options window.
- **Paste:** a Paste button shows beside a text box while you have text copied.
- **Buffs:** hold a buff, then tap **Remove**. This works outside fights.
- A second tap ends Stealth, a form or an aspect, on every button.
- **Folding phones:** in **Auto**, ForeverGo can switch to the Virtual pad when you half-fold the phone. Turn it on in the Virtual pad settings. [lucasvllima](https://github.com/lucasvllima) made this in [#63](https://github.com/racha/ForeverGo/pull/63).
- **Samsung Xclipse:** two RADV drivers to download, for Android 14 or later. **Adreno 850:** the Turnip driver from 2 January to download.
- **Addons:** a **Made for ForeverGo** filter, and a mark on our own addons.
- [forevergo.app](https://forevergo.app) is translated into 14 languages.
- Addon makers can put their own buttons and windows into ForeverGo.

## Changed

- **Fishing mode is now Portrait mode:** the game upright, for everything you do. Turn it on in **Settings → Controls → Extra modes**, then tap it in the **Quick Menu**. Fishing has its own switch now, see above.
- The target frame is closer to yours, with your target's target beside it. Frames you moved stay where you put them.
- A loot window you moved now also opens there while game windows are docked on the left.
- Buttons vibrate as your finger lands. A failed cast no longer vibrates.
- **Record a problem** is now called **Debug a problem**.

## Fixes

- The red out-of-range mark also shows for the enemy the game has picked for you, before you target it.
- Pasting text into the game is instant, and ForeverGo's messages now show above the keyboard instead of behind it.
- **Reset layout** in Portrait mode no longer clears your landscape layout. Edit Mode works in Landscape mode only, and the settings now say so.
- On some phones the game closed a few seconds after its window appeared.
- On Mali phones with the phone's own driver, the game no longer holds on to memory it is done with. Tell us how long you can play now.
- The camera turns with a thumb that rested first, and no longer jumps when you turn right after tapping a spell.
- The character stops when you lift your thumb from the move stick, also with another finger on the screen.
- With Game login, the login file is also wiped when Android ends the app.
- After you change the wheel's size in the game, **Jump** could stop working until the next reload. ForeverGo now asks for that reload when you close the settings.
- Your buff and debuff rows no longer jump for a moment when a game setting changes.
- **Update all** no longer covers the tabs on narrow screens.

Everything in the last update is in the [Beta 6 release notes](https://github.com/racha/ForeverGo/releases/tag/v0.0.1-beta.6%2B600).

## Known problems

- **Pixel 10 and 11:** support is still experimental, and the game may not start.
- **Phones with 8 GB of memory or less:** if textures look worse or the game won't start, set **Settings → Graphics → Driver → Fine tuning → Video memory limit** to 4 GB and tell us.
- **Legacy frame generation** may not work on Mali, Xclipse and PowerVR, and it can add no frames on some phones, such as the Galaxy S26 Ultra. If you see no extra frames with it, use **Native (renderer)**.
- With frame generation at 2× or more on the **Legacy** backend, the FPS limit, **Save when idle** and **Cool down when hot** have no effect.
- With frame generation at 2× and a low FPS limit, such as 20 FPS, movement can look uneven.

If the game crashes or looks wrong after you change a graphics setting, use **Settings → Graphics → Driver → Reset all**.

## Thanks

To EternalWangDev and lucasvllima for their pull requests. lucasvllima also made the battery savings in [#53](https://github.com/racha/ForeverGo/pull/53), which have been on for everyone since Beta 6. And to the projects these changes came from:

- [WoWForeverywhere](https://github.com/YoruDev-Ryland/WoWForeverywhere), grutamu: the game closing at the start ([#120](https://github.com/YoruDev-Ryland/WoWForeverywhere/pull/120)) and shared buffers ([#122](https://github.com/YoruDev-Ryland/WoWForeverywhere/pull/122))
- [We Have Phones](https://github.com/ashmerra/wehavephones) by ashmerra (MIT): the memory fix for Mali
- [radv-xclipse](https://github.com/JimVulkan/radv-xclipse) by JimVulkan (MIT): the drivers for Samsung Xclipse
- [Banners-Turnip](https://github.com/The412Banner/Banners-Turnip) by The412Banner (GPL-3.0): the driver for Adreno 850

## Files

- `ForeverGo-v0.0.1-beta.6.1+601.apk`: the app for every region but mainland China.
- `Mainland-China-ForeverGo-v0.0.1-beta.6.1-cn+135.apk`: the app for mainland China accounts.
- `ForeverGo-addon-v0.0.1-beta.6.1+601.zip`: the touch UI addon on its own. The app installs it for you; you only need this to install it by hand.
- `WoW-Foreverywhere.apk`: the first file again, under the name beta 1's updater looks for. You don't need to download it.

Each app has a `.sha256` file to check it against. You can also check them with GitHub's attestation: [how to check a download](https://github.com/racha/ForeverGo#check-where-a-download-came-from).

## Update

Close the game, then open **Settings → App** and tap **Update app**. It installs over the top; your sign-in, settings and addons stay.

New install: [forevergo.app](https://forevergo.app). ForeverGo Dev test builds install separately, so you can keep or remove them.

Tell us how it runs in the [ForeverGo Discord](https://discord.gg/CZVhmYg8qa). Include your phone model, GPU and Android version. For confirmed bugs, open a [GitHub issue](https://github.com/racha/ForeverGo/issues).

ForeverGo is not affiliated with or endorsed by Blizzard Entertainment or NetEase.
