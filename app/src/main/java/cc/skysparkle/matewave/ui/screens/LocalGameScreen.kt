package cc.skysparkle.matewave.ui.screens

import android.annotation.SuppressLint
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.webkit.WebViewAssetLoader

private val PageBackground = Color(0xFF121413)
/** Shown in the menu and above the board so it is clear which build is installed. */
const val BUILD_LABEL = "build 2026-12-06 a"
private const val ASSET_DOMAIN = "appassets.androidplatform.net"
private const val LOCAL_BOARD_URL = "https://$ASSET_DOMAIN/assets/localboard/index.html"

private sealed interface BoardState {
    data object Loading : BoardState
    data object Ready : BoardState
    data class Failed(val report: String) : BoardState
}

/**
 * Pass and play on one phone. The board is Lichess' Chessground with chess.js for the rules,
 * served from the app's own assets through WebViewAssetLoader (see `localboard-web`);
 * nothing is loaded from the network.
 *
 * Two defences against the "black board" failure seen on low-end phones:
 *  - the WebView renders in software (LAYER_TYPE_SOFTWARE): GPU-composited WebViews inside
 *    Compose paint nothing but black on some weak GPUs, while the rest of the app is fine;
 *  - if the page still does not signal readiness, the failure is explained by a native
 *    Compose overlay (which always paints) instead of a silent black box.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun LocalGameScreen(onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    val currentOnBack = rememberUpdatedState(onBack)
    var boardState by remember { mutableStateOf<BoardState>(BoardState.Loading) }
    val currentState = rememberUpdatedState(boardState)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(PageBackground)
            .statusBarsPadding()
            .navigationBarsPadding()
    ) {
    // Native strip (not part of the web page): always shows a way back to the menu.
    Row(
        modifier = Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            "←  Menu",
            color = Color.White,
            fontSize = 16.sp,
            modifier = Modifier.clickable(onClick = onBack).padding(horizontal = 12.dp, vertical = 10.dp)
        )
        Text(BUILD_LABEL, color = Color(0xFF9AA39D), fontSize = 12.sp)
    }
    Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { context ->
            WebView(context).apply {
                // Software rendering: on some low-end GPUs a hardware-composited WebView
                // inside Compose shows only black. A chess board does not need the GPU.
                setLayerType(View.LAYER_TYPE_SOFTWARE, null)
                setBackgroundColor(0xFF121413.toInt())
                keepScreenOn = true
                overScrollMode = View.OVER_SCROLL_NEVER
                isVerticalScrollBarEnabled = false
                isHorizontalScrollBarEnabled = false
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = false
                settings.allowFileAccess = false
                settings.allowContentAccess = false
                settings.setSupportZoom(false)
                settings.builtInZoomControls = false

                val log = StringBuilder()
                fun fullReport(title: String): String {
                    val pkg = if (Build.VERSION.SDK_INT >= 26) WebView.getCurrentWebViewPackage()?.let { "${it.packageName} ${it.versionName}" } else "?"
                    return "$title\n\nAndroid ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}), ${Build.MODEL}\nWebView: $pkg\n\n$log"
                }
                fun fail(title: String) {
                    if (currentState.value !is BoardState.Ready) {
                        boardState = BoardState.Failed(fullReport(title))
                    }
                }

                val assetLoader = WebViewAssetLoader.Builder()
                    .setDomain(ASSET_DOMAIN)
                    .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(context))
                    .build()

                webViewClient = object : WebViewClient() {
                    override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                        return assetLoader.shouldInterceptRequest(request.url)
                    }

                    // The page never navigates away.
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true

                    override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                        log.append("load error ${request.url}: ${error.description}\n")
                        if (request.isForMainFrame) fail("The board page could not be loaded")
                    }

                    override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                        fail("The WebView process stopped (crashed=${detail.didCrash()})")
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

                loadUrl(LOCAL_BOARD_URL)

                // The page sets window.__ready when the board is up. Poll for it; if it never
                // comes, say so natively (the overlay always paints) and keep the page alive.
                val handler = Handler(Looper.getMainLooper())
                fun checkReady(attempt: Int) {
                    if (currentState.value is BoardState.Ready) return
                    evaluateJavascript("window.__ready === true") { ready ->
                        when {
                            ready == "true" -> boardState = BoardState.Ready
                            attempt >= 6 -> fail("The board did not start")
                            else -> handler.postDelayed({ checkReady(attempt + 1) }, 3000)
                        }
                    }
                }
                handler.postDelayed({ checkReady(1) }, 3000)
            }
        },
        onRelease = { webView ->
            webView.removeJavascriptInterface("Android")
            webView.destroy()
        }
    )
    when (val state = boardState) {
        is BoardState.Loading -> {
            Text(
                "Loading board…",
                color = Color(0xFFB6F23A),
                fontSize = 18.sp,
                modifier = Modifier.align(Alignment.Center)
            )
        }
        is BoardState.Failed -> {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color(0xFF440000))
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp)
            ) {
                Text(state.report, color = Color.White, fontSize = 13.sp)
            }
        }
        is BoardState.Ready -> Unit
    }
    }
    }
}
