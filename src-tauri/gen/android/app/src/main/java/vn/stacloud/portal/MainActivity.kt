package vn.stacloud.portal

import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.net.http.SslError
import android.os.Bundle
import android.os.Build
import android.os.Environment
import android.view.Gravity
import android.view.View
import android.webkit.*
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

private const val PORTAL = "https://portal.stacloud.eu.cc/"

class MainActivity : TauriActivity() {
    override val handleBackNavigation: Boolean = true
    private var pendingDownload: (() -> Unit)? = null
    private val downloadPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val action = pendingDownload
        pendingDownload = null
        if (granted) action?.invoke()
        else Toast.makeText(this, R.string.download_unavailable, Toast.LENGTH_LONG).show()
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val content = findViewById<View>(android.R.id.content)
        ViewCompat.setOnApplyWindowInsetsListener(content) { view, insets ->
            val safe = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            val keyboard = insets.getInsets(WindowInsetsCompat.Type.ime())
            view.setPadding(safe.left, safe.top, safe.right, maxOf(safe.bottom, keyboard.bottom))
            WindowInsetsCompat.CONSUMED
        }
        ViewCompat.requestApplyInsets(content)
    }

    override fun onPause() {
        CookieManager.getInstance().flush()
        super.onPause()
    }

    override fun onWebViewCreate(webView: WebView) {
        super.onWebViewCreate(webView)
        // Wry installs its clients and attaches the view AFTER this callback.
        // Configure on the next UI turn so the delegates and parent exist.
        webView.post { configurePortal(webView) }
    }

    private fun configurePortal(webView: WebView) {
        webView.settings.apply {
            allowFileAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(false)
            javaScriptCanOpenWindowsAutomatically = false
        }
        CookieManager.getInstance().setAcceptCookie(true)
        // Keep Tauri's WebChromeClient, file picker and Back handling.
        val originalClient = webView.webViewClient
        val message = TextView(this).apply {
            text = getString(R.string.connection_error)
            textSize = 18f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        val errorPanel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
            setBackgroundColor(Color.rgb(15, 23, 42))
            visibility = View.GONE
            addView(message)
            addView(Button(this@MainActivity).apply {
                text = getString(R.string.retry)
                setOnClickListener { webView.loadUrl(PORTAL) }
            })
            addView(Button(this@MainActivity).apply {
                text = getString(R.string.open_browser)
                setOnClickListener { openExternal(Uri.parse(PORTAL)) }
            })
        }
        val parent = webView.parent as android.view.ViewGroup
        parent.addView(errorPanel, android.view.ViewGroup.LayoutParams(-1, -1))
        var failed = false
        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (!request.isForMainFrame) return request.url.scheme !in setOf("https", "http", "about")
                if (isPortal(request.url)) return originalClient.shouldOverrideUrlLoading(view, request)
                openExternal(request.url)
                return true
            }
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                originalClient.shouldInterceptRequest(view, request)
            override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
                failed = false
                message.text = getString(R.string.connection_error)
                errorPanel.visibility = View.GONE
                originalClient.onPageStarted(view, url, favicon)
            }
            override fun onPageFinished(view: WebView, url: String) {
                originalClient.onPageFinished(view, url)
                if (!failed) errorPanel.visibility = View.GONE
            }
            override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) =
                originalClient.doUpdateVisitedHistory(view, url, isReload)
            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                originalClient.onReceivedError(view, request, error)
                if (request.isForMainFrame) {
                    failed = true
                    errorPanel.visibility = View.VISIBLE
                    errorPanel.bringToFront()
                }
            }
            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                originalClient.onReceivedHttpError(view, request, response)
                // Preserve login and Cloudflare challenge responses.
                if (request.isForMainFrame && response.statusCode >= 500) {
                    failed = true
                    errorPanel.visibility = View.VISIBLE
                    errorPanel.bringToFront()
                }
            }
            override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
                handler.cancel()
                failed = true
                message.text = getString(R.string.certificate_error)
                errorPanel.visibility = View.VISIBLE
                errorPanel.bringToFront()
            }
        }
        webView.setDownloadListener { url, userAgent, disposition, mimeType, _ ->
            if (isPortal(Uri.parse(webView.url ?: ""))) {
                val action = { download(Uri.parse(url), userAgent, disposition, mimeType) }
                if (Build.VERSION.SDK_INT <= 28 && ContextCompat.checkSelfPermission(this, android.Manifest.permission.WRITE_EXTERNAL_STORAGE) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    pendingDownload = action
                    downloadPermission.launch(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                } else action()
            }
        }
    }

    private fun isPortal(uri: Uri): Boolean =
        uri.scheme == "https" && uri.host == "portal.stacloud.eu.cc" &&
            (uri.port == -1 || uri.port == 443) && uri.userInfo == null

    private fun openExternal(uri: Uri) {
        if (uri.scheme !in setOf("https", "http", "mailto", "tel") || uri.userInfo != null) return
        try {
            startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
        } catch (_: ActivityNotFoundException) {
            Toast.makeText(this, R.string.no_external_app, Toast.LENGTH_LONG).show()
        }
    }

    private fun download(uri: Uri, userAgent: String?, disposition: String?, mimeType: String?) {
        if (uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null) {
            Toast.makeText(this, R.string.download_unavailable, Toast.LENGTH_LONG).show()
            return
        }
        try {
            val filename = URLUtil.guessFileName(uri.toString(), disposition, mimeType)
                .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
                .take(180).ifBlank { "portal-download" }
            val request = DownloadManager.Request(uri)
                .setTitle(filename)
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, filename)
            if (!mimeType.isNullOrBlank()) request.setMimeType(mimeType)
            if (!userAgent.isNullOrBlank()) request.addRequestHeader("User-Agent", userAgent)
            // Never copy Portal session cookies to a different download host.
            CookieManager.getInstance().getCookie(uri.toString())?.let { request.addRequestHeader("Cookie", it) }
            (getSystemService(DOWNLOAD_SERVICE) as DownloadManager).enqueue(request)
            Toast.makeText(this, R.string.download_started, Toast.LENGTH_LONG).show()
        } catch (_: Exception) {
            Toast.makeText(this, R.string.download_unavailable, Toast.LENGTH_LONG).show()
        }
    }
}
