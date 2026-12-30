package cz.eetfotak.app

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.FileInputStream
import java.io.IOException
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.cert.X509Certificate
import java.util.concurrent.Executors

/**
 * Nativní podepisování pro EET 2.0.
 *
 * Pokladní certifikát (.p12 / PKCS#12) se načítá přes Android KeyStore a
 * podpis RSA-SHA256 (http://www.w3.org/2001/04/xmldsig-more#rsa-sha256)
 * se počítá zde. Privátní klíč nikdy neopouští nativní vrstvu.
 */
class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                val password = call.argument<String>("password") ?: ""
                if (path == null) {
                    result.error("ARGUMENT", "Chybí cesta k certifikátu", null)
                    return@setMethodCallHandler
                }
                executor.execute {
                    try {
                        val (key, cert) = loadP12(path, password)
                        val value: Any = when (call.method) {
                            "info" -> mapOf(
                                "certificate" to cert.encoded,
                                "subject" to cert.subjectX500Principal.name,
                                "issuer" to cert.issuerX500Principal.name,
                                "notBefore" to cert.notBefore.time,
                                "notAfter" to cert.notAfter.time,
                            )
                            "sign" -> {
                                val data = call.argument<ByteArray>("data")
                                    ?: throw IllegalArgumentException("Chybí data k podpisu")
                                Signature.getInstance("SHA256withRSA").run {
                                    initSign(key)
                                    update(data)
                                    sign()
                                }
                            }
                            else -> {
                                mainHandler.post { result.notImplemented() }
                                return@execute
                            }
                        }
                        mainHandler.post { result.success(value) }
                    } catch (e: IOException) {
                        // KeyStore.load hlásí špatné heslo i poškozený soubor jako IOException.
                        mainHandler.post { result.error("P12_LOAD", e.message, null) }
                    } catch (e: Exception) {
                        mainHandler.post { result.error("SIGN", e.message, null) }
                    }
                }
            }
    }

    private fun loadP12(path: String, password: String): Pair<PrivateKey, X509Certificate> {
        val pass = password.toCharArray()
        val ks = KeyStore.getInstance("PKCS12")
        FileInputStream(path).use { ks.load(it, pass) }
        val alias = ks.aliases().toList().firstOrNull { ks.isKeyEntry(it) }
            ?: throw IllegalStateException("Soubor neobsahuje privátní klíč")
        val key = ks.getKey(alias, pass) as PrivateKey
        val cert = ks.getCertificate(alias) as X509Certificate
        return key to cert
    }

    companion object {
        private const val CHANNEL = "cz.eetfotak/signer"
    }
}
