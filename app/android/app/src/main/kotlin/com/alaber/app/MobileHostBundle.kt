package com.alaber.app

import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.ZipInputStream

/** Build-pinned app assets only. Never downloads executables or opens Flutter's DB. */
object MobileHostBundle {
    private fun hash(input: InputStream): String = input.use {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(65536)
        while (true) { val n = it.read(buffer); if (n < 0) break; digest.update(buffer, 0, n) }
        digest.digest().joinToString("") { value -> "%02x".format(value) }
    }
    private fun safe(root: File, name: String): File {
        require(name.isNotEmpty() && !name.startsWith("/") && !name.contains('\\') &&
            name.split('/').none { it.isEmpty() || it == "." || it == ".." })
        val file = File(root, name)
        require(file.canonicalPath == file.absolutePath && file.canonicalPath.startsWith(root.canonicalPath + "/"))
        return file
    }
    fun install(context: Context, pin: String): File {
        require(pin.matches(Regex("[a-f0-9]{64}")) && pin == BuildConfig.MOBILE_HOST_PIN)
        val bytes = context.assets.open("mobile_host/host-manifest.json").use { it.readBytes() }
        require(hash(bytes.inputStream()) == pin)
        val manifest = JSONObject(String(bytes, Charsets.UTF_8))
        require(manifest.getInt("schema") == 1 && !manifest.getBoolean("authorityReady") &&
            !manifest.getBoolean("productionReady") && manifest.getBoolean("dependenciesIncluded"))
        require(manifest.getString("nodeVersion") == "v24.20.0" && manifest.getString("mobileVersion") == "24.20.0-0")
        val native = File(context.applicationInfo.nativeLibraryDir, "libnode.so")
        val libraries = manifest.getJSONObject("nativeLibraries")
        val abi = Build.SUPPORTED_ABIS.firstOrNull { libraries.has(it) } ?: error("unsupported_abi")
        val expected = libraries.getJSONObject(abi)
        require(native.length() == expected.getLong("bytes") && hash(native.inputStream()) == expected.getString("sha256"))
        val zipSha = manifest.getString("archiveSha256")
        require(hash(context.assets.open("mobile_host/server.zip")) == zipSha)
        val entries = manifest.getJSONObject("files")
        require(entries.length() in 1..20000)
        // Android may expose its trusted app root through /data/user/0 aliases.
        // Canonicalize that OS-provided anchor, not an untrusted child path.
        val base = File(context.noBackupFilesDir.canonicalFile, "mobile-host-runtime").apply { mkdirs() }
        require(base.canonicalPath == base.absolutePath)
        val target = File(base, pin)
        fun verify(root: File) {
            val names = entries.keys()
            while (names.hasNext()) {
                val name = names.next(); val file = safe(root, name); val entry = entries.getJSONObject(name)
                require(file.isFile && file.length() == entry.getLong("bytes") && hash(file.inputStream()) == entry.getString("sha256"))
            }
        }
        if (target.exists()) { verify(target); return target }
        val staging = File(base, "$pin.staging-${UUID.randomUUID()}")
        check(staging.mkdir())
        try {
            val seen = HashSet<String>()
            ZipInputStream(context.assets.open("mobile_host/server.zip")).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    require(!entry.isDirectory && entries.has(entry.name) && seen.add(entry.name))
                    val item = entries.getJSONObject(entry.name)
                    val file = safe(staging, entry.name)
                    file.parentFile!!.mkdirs()
                    var size = 0L
                    file.outputStream().use { output ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            val n = zip.read(buffer); if (n < 0) break
                            size += n; require(size <= item.getLong("bytes")); output.write(buffer, 0, n)
                        }
                    }
                    require(size == item.getLong("bytes")); zip.closeEntry()
                }
            }
            require(seen.size == entries.length()); verify(staging)
            check(staging.renameTo(target)); return target
        } finally {
            // Only this invocation's disposable staging bundle, never user/workspace data.
            if (staging.exists()) staging.deleteRecursively()
        }
    }
}
