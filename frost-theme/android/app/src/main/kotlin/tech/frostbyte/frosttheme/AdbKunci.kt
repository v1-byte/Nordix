package tech.frostbyte.frosttheme

import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.Signature
import java.security.cert.Certificate
import java.security.cert.CertificateFactory
import java.security.spec.PKCS8EncodedKeySpec

/** Kunci RSA dan sertifikat self-signed untuk ADB. Dibuat sekali, tanpa pustaka tambahan. */
object AdbKunci {
    fun muat(dir: File): Pair<PrivateKey, Certificate> {
        val fileKunci = File(dir, "adb_kunci.pk8")
        val fileSertifikat = File(dir, "adb_sertifikat.der")
        if (!fileKunci.exists() || !fileSertifikat.exists()) {
            val pasangan = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
            fileKunci.writeBytes(pasangan.private.encoded)
            fileSertifikat.writeBytes(sertifikat(pasangan))
        }
        val kunci = KeyFactory.getInstance("RSA").generatePrivate(PKCS8EncodedKeySpec(fileKunci.readBytes()))
        val cert = fileSertifikat.inputStream().use { CertificateFactory.getInstance("X.509").generateCertificate(it) }
        return kunci to cert
    }

    /** Satu elemen DER: tag, panjang, isi. */
    private fun der(tag: Int, vararg isi: ByteArray): ByteArray {
        val badan = ByteArrayOutputStream().apply { isi.forEach { write(it) } }.toByteArray()
        val n = badan.size
        val panjang = when {
            n < 128 -> byteArrayOf(n.toByte())
            n < 256 -> byteArrayOf(0x81.toByte(), n.toByte())
            else -> byteArrayOf(0x82.toByte(), (n shr 8).toByte(), n.toByte())
        }
        return byteArrayOf(tag.toByte()) + panjang + badan
    }

    private fun byte(vararg b: Int) = ByteArray(b.size) { b[it].toByte() }

    private fun sertifikat(pasangan: KeyPair): ByteArray {
        // sha256WithRSAEncryption
        val algoritma = der(0x30, der(0x06, byte(0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0b)), der(0x05))
        // CN=Nordix
        val nama = der(0x30, der(0x31, der(0x30, der(0x06, byte(0x55, 0x04, 0x03)), der(0x0c, "Nordix".toByteArray()))))
        val masaBerlaku = der(0x30, der(0x17, "200101000000Z".toByteArray()), der(0x17, "491231235959Z".toByteArray()))
        val isi = der(
            0x30,
            der(0xa0, der(0x02, byte(2))), der(0x02, byte(1)), algoritma, nama, masaBerlaku, nama,
            pasangan.public.encoded,
        )
        val tanda = Signature.getInstance("SHA256withRSA").run {
            initSign(pasangan.private)
            update(isi)
            sign()
        }
        return der(0x30, isi, algoritma, der(0x03, byte(0), tanda))
    }
}
