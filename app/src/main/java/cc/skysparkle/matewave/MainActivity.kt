package cc.skysparkle.matewave

import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import cc.skysparkle.matewave.ui.components.AppBackdrop
import cc.skysparkle.matewave.ui.screens.LicensesScreen
import cc.skysparkle.matewave.ui.screens.LocalGameScreen
import cc.skysparkle.matewave.ui.screens.MainMenuScreen
import cc.skysparkle.matewave.ui.theme.AppThemeState
import cc.skysparkle.matewave.ui.theme.MatewaveTheme

class MainActivity : ComponentActivity() {
    /** Asks for the highest refresh rate at the current resolution, for smoother animations. */
    private fun enableHighRefreshRate() {
        runCatching {
            val screen: android.view.Display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            val current = screen.mode
            val best = screen.supportedModes
                .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The app has one dark look: light system bar icons over the dark backdrop.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT)
        )
        enableHighRefreshRate()
        AppThemeState.load(this)
        setContent {
            MatewaveTheme {
                Box(modifier = Modifier.fillMaxSize()) {
                    AppBackdrop()
                    AppNavHost()
                }
            }
        }
    }
}

@Composable
private fun AppNavHost() {
    val navController = rememberNavController()
    // No screen transitions: a fading Compose layer can turn a WebView black on some phones.
    NavHost(
        navController = navController,
        startDestination = "menu",
        enterTransition = { EnterTransition.None },
        exitTransition = { ExitTransition.None },
        popEnterTransition = { EnterTransition.None },
        popExitTransition = { ExitTransition.None },
    ) {
        composable("menu") {
            MainMenuScreen(
                onPlay = { navController.navigate("localGame") },
                onLicenses = { navController.navigate("licenses") }
            )
        }
        composable("localGame") {
            LocalGameScreen(onBack = { navController.popBackStack() })
        }
        composable("licenses") {
            LicensesScreen(onBack = { navController.popBackStack() })
        }
    }
}
