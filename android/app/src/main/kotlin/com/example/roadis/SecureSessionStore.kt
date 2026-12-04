package com.example.roadis

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class SecureSessionStore(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "roadis_session.enc"))

    fun read(): String? {
        val payload = try {
            file.readFully()
        } catch (error: FileNotFoundException) {
            if (file.baseFile.exists()) throw error
            return null
        }
        require(payload.size > IV_END && payload[0] == FORMAT_VERSION)
        val key = requireNotNull(loadKeyStore().getKey(KEY_ALIAS, null) as? SecretKey)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        val iv = payload.copyOfRange(1, IV_END)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
        return cipher.doFinal(payload, IV_END, payload.size - IV_END).toString(Charsets.UTF_8)
    }

    fun write(session: String) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        check(cipher.iv.size == IV_LENGTH)
        val payload = byteArrayOf(FORMAT_VERSION) + cipher.iv +
            cipher.doFinal(session.toByteArray(Charsets.UTF_8))

        val output = file.startWrite()
        try {
            output.write(payload)
            output.fd.sync()
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
        file.finishWrite(output)
        check(file.readFully().contentEquals(payload))
    }

    fun delete() {
        // Either operation prevents restore if the other one fails.
        try {
            loadKeyStore().deleteEntry(KEY_ALIAS)
        } finally {
            file.delete()
            val base = file.baseFile
            check(!base.exists() && !File(base.path + ".bak").exists() && !File(base.path + ".new").exists())
        }
    }

    private fun getOrCreateKey(): SecretKey {
        val existing = loadKeyStore().getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEY_STORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    private fun loadKeyStore() = KeyStore.getInstance(KEY_STORE).apply { load(null) }

    private companion object {
        const val KEY_STORE = "AndroidKeyStore"
        const val KEY_ALIAS = "roadis_session_v1"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val FORMAT_VERSION: Byte = 1
        const val IV_LENGTH = 12
        const val IV_END = 1 + IV_LENGTH
        const val TAG_BITS = 128
    }
}
