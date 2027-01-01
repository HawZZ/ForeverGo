package app.gamenative.wow.ui.components

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
import androidx.compose.material.icons.automirrored.rounded.ExitToApp
import androidx.compose.material.icons.automirrored.rounded.Help
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.AcUnit
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AspectRatio
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.BatteryFull
import androidx.compose.material.icons.rounded.BatterySaver
import androidx.compose.material.icons.rounded.BugReport
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.DesktopWindows
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FilterNone
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.Fullscreen
import androidx.compose.material.icons.rounded.Gamepad
import androidx.compose.material.icons.rounded.Gesture
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Keyboard
import androidx.compose.material.icons.rounded.Landscape
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Phishing
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.Smartphone
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.Thermostat
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/** The app's icons, by what they stand for: filled Material icons with round corners, and a pair of line drawings of our own. */
object FwIcons {
    val Account get() = Icons.Rounded.Person
    val Add get() = Icons.Rounded.Add
    val Addons get() = Icons.Rounded.Extension
    val AppInfo get() = Icons.Rounded.Info
    val Arrow get() = Icons.AutoMirrored.Rounded.ArrowForward
    val Auto get() = Icons.Rounded.AutoAwesome
    val AutoRun get() = Icons.AutoMirrored.Rounded.DirectionsRun
    val Back get() = Icons.AutoMirrored.Rounded.ArrowBack
    val Battery get() = Icons.Rounded.BatteryFull
    val Brightness get() = Icons.Rounded.LightMode
    val Check get() = Icons.Rounded.Check
    val Checked get() = Icons.Rounded.CheckCircle
    val Chip get() = Icons.Rounded.Memory
    val Close get() = Icons.Rounded.Close
    val Controller get() = Icons.Rounded.SportsEsports
    val CoolDown get() = Icons.Rounded.AcUnit
    val Debug get() = Icons.Rounded.BugReport
    val Delete get() = Icons.Rounded.Delete
    val Desktop get() = Icons.Rounded.DesktopWindows
    val Detailed get() = Icons.Rounded.Landscape
    val Download get() = Icons.Rounded.Download
    val Exit get() = Icons.AutoMirrored.Rounded.ExitToApp
    val External get() = Icons.AutoMirrored.Rounded.OpenInNew
    val Fast get() = Icons.Rounded.Speed
    val Files get() = Icons.Rounded.Folder
    val FixStick get() = Icons.Rounded.Refresh
    val FrameGen get() = Icons.Rounded.FilterNone
    val Game get() = Icons.Rounded.Shield
    val Gesture get() = Icons.Rounded.Gesture
    val Heart get() = Icons.Rounded.Favorite
    val Heat get() = Icons.Rounded.Thermostat
    val Help get() = Icons.AutoMirrored.Rounded.Help
    val Home get() = Icons.Rounded.Home
    val IdleSaver get() = Icons.Rounded.BatterySaver
    val Keyboard get() = Icons.Rounded.Keyboard
    val Language get() = Icons.Rounded.Language
    val Layout get() = Icons.Rounded.Gamepad
    val Lock get() = Icons.Rounded.Lock
    val Mic get() = Icons.Rounded.Mic
    val Minus get() = Icons.Rounded.Remove
    val More get() = Icons.Rounded.MoreHoriz
    val Next get() = Icons.AutoMirrored.Rounded.KeyboardArrowRight
    val Night get() = Icons.Rounded.DarkMode
    val Paste get() = Icons.Rounded.ContentPaste
    val Phone get() = Icons.Rounded.Smartphone
    val Picture get() = Icons.Rounded.Image
    val Play get() = Icons.Rounded.PlayArrow
    val Region get() = Icons.Rounded.Place
    val RenderScale get() = Icons.Rounded.Fullscreen
    val Reload get() = Icons.Rounded.Refresh
    val Report get() = Icons.Rounded.Description
    val Resolution get() = Icons.Rounded.AspectRatio
    val Search get() = Icons.Rounded.Search
    val Settings get() = Icons.Rounded.Settings
    val Share get() = Icons.Rounded.Share
    val Star get() = Icons.Rounded.Star
    val StarOff get() = Icons.Rounded.StarBorder
    val Stats get() = Icons.Rounded.BarChart
    val Storage get() = Icons.Rounded.Storage
    val Tips get() = Icons.Rounded.Lightbulb
    val Touch get() = Icons.Rounded.TouchApp
    val Tune get() = Icons.Rounded.Tune
    val Fishing get() = Icons.Rounded.Phishing

    /** A lying phone being turned upright, and an upright one laid down. */
    val TurnUpright = lines("TurnUpright", "M4.5,3H10.5A2,2 0 0 1 12.5,5V19A2,2 0 0 1 10.5,21H4.5A2,2 0 0 1 2.5,19V5A2,2 0 0 1 4.5,3Z M6.2,17.5H8.8 M21.5,17V12A6,6 0 0 0 15.5,6 M18.2,3.3L15.5,6L18.2,8.7")
    val TurnSideways = lines("TurnSideways", "M21,19.5V13.5A2,2 0 0 0 19,11.5H5A2,2 0 0 0 3,13.5V19.5A2,2 0 0 0 5,21.5H19A2,2 0 0 0 21,19.5Z M6.5,17.8V15.2 M7,2.5H12A6,6 0 0 1 18,8.5 M20.7,5.8L18,8.5L15.3,5.8")
    val Vibration get() = Icons.Rounded.Vibration
    val Wrench get() = Icons.Rounded.Build

    private fun lines(name: String, path: String) = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f)
        .addPath(addPathNodes(path), stroke = SolidColor(Color.Black), strokeLineWidth = 2f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round)
        .build()
}
