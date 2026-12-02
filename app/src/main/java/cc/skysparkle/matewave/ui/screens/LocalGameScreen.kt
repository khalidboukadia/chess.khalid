package cc.skysparkle.matewave.ui.screens

import android.annotation.SuppressLint
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.viewinterop.AndroidView

private val PageBackground = Color(0xFF121413)
private const val LOCAL_BOARD_URL = "file:///android_asset/localboard/index.html"

/**
 * Pass and play on one phone. The board is Lichess' Chessground with chess.js for the rules,
 * shown from the app's own assets (see `localboard-web`); nothing is loaded from the network.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun LocalGameScreen(onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    val currentOnBack = rememberUpdatedState(onBack)

    AndroidView(
        modifier = Modifier
            .fillMaxSize()
            .background(PageBackground)
            .statusBarsPadding()
            .navigationBarsPadding(),
        factory = { context ->
            WebView(context).apply {
                setBackgroundColor(0xFF121413.toInt())
                keepScreenOn = true
                overScrollMode = View.OVER_SCROLL_NEVER
                isVerticalScrollBarEnabled = false
                isHorizontalScrollBarEnabled = false
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = false
                // Assets under file:///android_asset stay reachable; nothing else on the device is.
                settings.allowFileAccess = false
                settings.allowContentAccess = false
                settings.setSupportZoom(false)
                settings.builtInZoomControls = false
                webViewClient = object : WebViewClient() {
                    // The page never navigates away.
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
                }
                addJavascriptInterface(object {
                    @JavascriptInterface
                    fun exit() {
                        post { currentOnBack.value() }
                    }
                }, "Android")
                loadUrl(LOCAL_BOARD_URL)
            }
        },
        onRelease = { webView ->
            webView.removeJavascriptInterface("Android")
            webView.destroy()
        }
    )
}
