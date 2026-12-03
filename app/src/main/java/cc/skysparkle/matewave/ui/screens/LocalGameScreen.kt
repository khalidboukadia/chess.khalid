package cc.skysparkle.matewave.ui.screens

import android.annotation.SuppressLint
import android.view.View
import android.webkit.JavascriptInterface
import android.os.Build
import android.webkit.ConsoleMessage
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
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
private const val LOCAL_BOARD_ASSET = "localboard/index.html"
private const val LOCAL_BOARD_BASE = "https://appassets.androidplatform.net/"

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
                // The page is one self-contained html string from the app's assets: no file access needed.
                settings.allowFileAccess = false
                settings.allowContentAccess = false
                settings.setSupportZoom(false)
                settings.builtInZoomControls = false

                val log = StringBuilder()
                fun report(title: String) {
                    val pkg = if (Build.VERSION.SDK_INT >= 26) WebView.getCurrentWebViewPackage()?.let { "${it.packageName} ${it.versionName}" } else "?"
                    val text = ("$title\n\nAndroid ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}), ${Build.MODEL}\nWebView: $pkg\n\n$log")
                        .replace("&", "&amp;").replace("<", "&lt;")
                    loadDataWithBaseURL(null, "<body style='background:#400;color:#fff;font:13px monospace;padding:16px;white-space:pre-wrap'>$text", "text/html", "utf-8", null)
                }

                webViewClient = object : WebViewClient() {
                    // The page never navigates away.
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true

                    override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                        log.append("load error ${request.url}: ${error.description}\n")
                    }

                    override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                        report("The WebView process stopped (crashed=${detail.didCrash()})")
                        return true
                    }
                }
                webChromeClient = object : WebChromeClient() {
                    override fun onConsoleMessage(m: ConsoleMessage): Boolean {
                        log.append("${m.messageLevel()} ${m.message()} (${m.sourceId()}:${m.lineNumber()})\n")
                        return true
                    }
                }
                addJavascriptInterface(object {
                    @JavascriptInterface
                    fun exit() {
                        post { currentOnBack.value() }
                    }
                }, "Android")

                val html = try {
                    context.assets.open(LOCAL_BOARD_ASSET).bufferedReader().use { it.readText() }
                } catch (e: Exception) {
                    log.append("cannot read $LOCAL_BOARD_ASSET: $e\n"); null
                }
                if (html == null) report("The board page is missing from the app") else {
                    loadDataWithBaseURL(LOCAL_BOARD_BASE, html, "text/html", "utf-8", null)
                    // If the page has not finished starting after a few seconds, show why on screen.
                    postDelayed({
                        evaluateJavascript("window.__ready === true") { ready ->
                            if (ready != "true") report("The board did not start")
                        }
                    }, 4000)
                }
            }
        },
        onRelease = { webView ->
            webView.removeJavascriptInterface("Android")
            webView.destroy()
        }
    )
}
