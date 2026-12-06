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
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature

private val PageBackground = Color(0xFF121413)
/** Shown in the menu and above the board so it is clear which build is installed. */
const val BUILD_LABEL = "build 2026-12-06 b"
private const val ASSET_DOMAIN = "appassets.androidplatform.net"
private const val LOCAL_BOARD_URL = "https://$ASSET_DOMAIN/assets/localboard/index.html"

/**
 * Pass and play on one phone. The board is Lichess' Chessground with chess.js for the rules,
 * served from the app's own assets through WebViewAssetLoader (see `localboard-web`).
 *
 * Diagnostic build: a native status panel above the WebView reports, in Compose (which
 * always paints), the three stages that must all succeed for the board to be visible:
 * the page's JavaScript finished (window.__ready), the WebView actually painted a frame
 * (visual state callback), or a failure with the captured console log. The panel can be
 * hidden once the board is on screen.
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun LocalGameScreen(onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    val currentOnBack = rememberUpdatedState(onBack)
    var jsReady by remember { mutableStateOf(false) }
    var framePainted by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var panelHidden by remember { mutableStateOf(false) }
    var showLog by remember { mutableStateOf(false) }
    val logState = remember { mutableStateOf("") }
    val paintedState = rememberUpdatedState(framePainted)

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
    // Native diagnostic panel: drawn by Compose, so it is visible even when the WebView
    // paints nothing. It names the exact stage where the board stops.
    if (!panelHidden) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color(0xFF1C1F1D))
                .padding(horizontal = 12.dp, vertical = 8.dp)
        ) {
            val pkg = remember {
                if (Build.VERSION.SDK_INT >= 26) WebView.getCurrentWebViewPackage()?.let { "${it.packageName} ${it.versionName}" } else null
            }
            Text("WebView: ${pkg ?: "none found"}", color = Color(0xFF9AA39D), fontSize = 12.sp)
            Text(
                "Board script: " + (if (jsReady) "started ✓" else "not started yet"),
                color = if (jsReady) Color(0xFFB6F23A) else Color.White, fontSize = 13.sp
            )
            Text(
                "Board picture: " + (if (framePainted) "painted ✓" else "not painted yet"),
                color = if (framePainted) Color(0xFFB6F23A) else Color.White, fontSize = 13.sp
            )
            if (failure != null) {
                Text(failure!!, color = Color(0xFFFF8080), fontSize = 13.sp)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                if (framePainted) {
                    Text(
                        "Hide this panel",
                        color = Color(0xFFB6F23A),
                        fontSize = 13.sp,
                        modifier = Modifier.clickable { panelHidden = true }.padding(vertical = 6.dp)
                    )
                }
                Text(
                    if (showLog) "Hide details" else "Show details",
                    color = Color(0xFF9AA39D),
                    fontSize = 13.sp,
                    modifier = Modifier.clickable { showLog = !showLog }.padding(vertical = 6.dp)
                )
            }
            if (showLog) {
                Text(
                    logState.value.ifEmpty { "(no messages yet)" },
                    color = Color.White,
                    fontSize = 11.sp,
                    modifier = Modifier
                        .height(160.dp)
                        .verticalScroll(rememberScrollState())
                        .padding(top = 4.dp)
                )
            }
        }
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
                fun note(text: String) {
                    log.append(text).append('\n')
                    logState.value = log.toString()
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

                    override fun onPageFinished(view: WebView, url: String) {
                        note("page finished loading")
                    }

                    override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                        note("load error ${request.url}: ${error.description}")
                        if (request.isForMainFrame) failure = "The board page could not be loaded."
                    }

                    override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                        note("render process gone, crashed=${detail.didCrash()}")
                        failure = "The WebView process stopped."
                        return true
                    }
                }
                webChromeClient = object : WebChromeClient() {
                    override fun onConsoleMessage(m: ConsoleMessage): Boolean {
                        note("${m.messageLevel()} ${m.message()} (${m.sourceId()}:${m.lineNumber()})")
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

                // Probe 1: did the page's script run to the end (window.__ready)?
                // Probe 2: did the WebView compositor ever produce a frame of the page?
                val handler = Handler(Looper.getMainLooper())
                if (WebViewFeature.isFeatureSupported(WebViewFeature.VISUAL_STATE_CALLBACK)) {
                    WebViewCompat.postVisualStateCallback(this, 1L, object : WebViewCompat.VisualStateCallback() {
                        override fun onVisualStateFlushed(requestId: Long) {
                            framePainted = true
                        }
                    })
                } else {
                    note("visual state callback not supported on this WebView")
                }
                fun checkReady(attempt: Int) {
                    if (jsReady) return
                    evaluateJavascript("window.__ready === true") { ready ->
                        when {
                            ready == "true" -> {
                                jsReady = true
                                // Nudge a repaint once the board exists.
                                invalidate()
                                handler.postDelayed({
                                    if (!paintedState.value) {
                                        note("script is ready but no frame was painted")
                                        failure = "The board runs but the WebView does not draw it on this phone."
                                    }
                                }, 6000)
                            }
                            attempt >= 8 -> failure = "The board did not start."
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
    if (!jsReady && failure == null) {
        Text(
            "Loading board…",
            color = Color(0xFFB6F23A),
            fontSize = 18.sp,
            modifier = Modifier.align(Alignment.Center)
        )
    }
    }
    }
}
