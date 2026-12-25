package me.skln.servicekeeper

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.core.net.toUri

/** The folders the user picked for backups: one on the phone, one in the cloud. */
internal object BackupFolders {
    val targets = listOf("local", "cloud")
    private const val AUTO = "service_keeper_auto_"
    private const val KEEP_AUTO = 10
    private const val ACCESS =
        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    private fun prefs(context: Context) =
        context.getSharedPreferences("backup_folders", Context.MODE_PRIVATE)

    private fun uri(context: Context, target: String): Uri? =
        prefs(context).getString(target, null)?.toUri()

    fun set(context: Context, target: String, tree: Uri) {
        context.contentResolver.takePersistableUriPermission(tree, ACCESS)
        clear(context, target, keep = tree)
        prefs(context).edit().putString(target, tree.toString()).apply()
    }

    fun clear(context: Context, target: String, keep: Uri? = null) {
        val old = uri(context, target) ?: return
        prefs(context).edit().remove(target).apply()
        val stillUsed = targets.any { it != target && uri(context, it) == old }
        if (old != keep && !stillUsed) {
            try { context.contentResolver.releasePersistableUriPermission(old, ACCESS) } catch (_: SecurityException) {}
        }
    }

    /** Folder names by target, for those that can still be written to. */
    fun labels(context: Context): Map<String, String> {
        val writable = context.contentResolver.persistedUriPermissions
            .filter { it.isWritePermission }.map { it.uri }
        return targets.mapNotNull { target ->
            uri(context, target)?.takeIf { it in writable }?.let { target to label(context, it) }
        }.toMap()
    }

    private fun label(context: Context, tree: Uri): String {
        val id = DocumentsContract.getTreeDocumentId(tree)
        if (tree.authority == "com.android.externalstorage.documents") {
            return id.substringAfter(':').ifEmpty { id.substringBefore(':') }
        }
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, id)
        return try {
            context.contentResolver.query(
                folder, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null
            )?.use { if (it.moveToFirst()) it.getString(0) else null }
        } catch (_: Exception) { null } ?: id
    }

    /** Writes the backup to every folder. Returns how many took it, or throws the first problem. */
    fun save(context: Context, content: String, stamp: String, automatic: Boolean): Int {
        var saved = 0
        var problem: Exception? = null
        for (target in labels(context).keys) {
            try {
                write(context, uri(context, target)!!, (if (automatic) AUTO else "service_keeper_backup_") + "$stamp.json", content)
                saved++
                if (automatic) prune(context, uri(context, target)!!)
            } catch (e: Exception) {
                problem = problem ?: e
            }
        }
        if (saved == 0 && problem != null) throw problem
        return saved
    }

    private fun write(context: Context, tree: Uri, name: String, content: String) {
        val resolver = context.contentResolver
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val file = DocumentsContract.createDocument(resolver, folder, "application/json", name)
            ?: throw java.io.IOException("Folder did not accept the file")
        try {
            resolver.openOutputStream(file)?.use { it.write(content.toByteArray()) }
                ?: throw java.io.IOException("Folder did not accept the file")
        } catch (e: Exception) {
            try { DocumentsContract.deleteDocument(resolver, file) } catch (_: Exception) {}
            throw e
        }
    }

    /** Which files to delete: automatic backups beyond the newest ones, never anything else. */
    internal fun surplus(names: List<String>): List<String> =
        names.filter { it.startsWith(AUTO) && it.endsWith(".json") }.sortedDescending().drop(KEEP_AUTO)

    private fun prune(context: Context, tree: Uri) = try {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val ids = mutableMapOf<String, String>()
        context.contentResolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_DOCUMENT_ID),
            null, null, null
        )?.use { while (it.moveToNext()) ids[it.getString(0)] = it.getString(1) }
        for (name in surplus(ids.keys.toList())) {
            DocumentsContract.deleteDocument(
                context.contentResolver, DocumentsContract.buildDocumentUriUsingTree(tree, ids.getValue(name))
            )
        }
    } catch (_: Exception) {
        // The backup itself is safe.
    }
}
