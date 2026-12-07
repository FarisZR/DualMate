package com.fariszr.dualmate.database

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.util.Log
import io.flutter.util.PathUtils
import java.io.File

internal class WidgetDatabase(context: Context) {
    private val dataDirectory = File(PathUtils.getDataDirectory(context))

    fun <T> query(
        sql: String,
        startMillis: Long,
        endMillis: Long,
        readRow: (Cursor) -> T
    ): WidgetQueryResult<T> {
        try {
            open()?.use { database ->
                database.rawQuery("PRAGMA busy_timeout = 5000", null).use { }
                val bounds = arrayOf(startMillis.toString(), endMillis.toString())
                database.rawQuery(sql, bounds).use { cursor ->
                    val rows = ArrayList<T>()
                    while (cursor.moveToNext()) rows.add(readRow(cursor))
                    return WidgetQueryResult(rows, successful = true)
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "Widget cache query failed", error)
        }
        return WidgetQueryResult(emptyList(), successful = false)
    }

    private fun open(): SQLiteDatabase? {
        val candidates = listOf(
            File(dataDirectory, "Database.db"),
            File(dataDirectory, "app_flutter/Database.db"),
            File(dataDirectory, "databases/Database.db")
        )
        for (path in candidates) {
            if (!path.isFile) continue
            try {
                return SQLiteDatabase.openDatabase(path.path, null, SQLiteDatabase.OPEN_READONLY)
            } catch (error: SQLiteException) {
                Log.w(TAG, "Widget cache could not be opened", error)
            }
        }
        return null
    }

    private companion object {
        const val TAG = "WidgetDatabase"
    }
}

data class WidgetQueryResult<T>(val entries: List<T>, val successful: Boolean)
