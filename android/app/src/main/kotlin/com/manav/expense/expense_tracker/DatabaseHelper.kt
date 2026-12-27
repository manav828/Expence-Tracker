package com.manav.expense.expense_tracker

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Log

class DatabaseHelper(context: Context) : SQLiteOpenHelper(context, ledgerFile(context), null, DATABASE_VERSION) {

    companion object {
        // Same account partition as DatabaseService. Supabase IDs are UUIDs.
        private fun ledgerFile(context: Context): String {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val owner = prefs.getString("flutter.alerts.owner", null) ?: "guest"
            val initial = prefs.getString("flutter.ledger.initialOwner", null)
            return if (initial == null || owner == initial) "expenses.db"
                   else "expenses_${android.net.Uri.encode(owner)}.db"
        }
        private const val DATABASE_VERSION = 1
        private const val TABLE_EXPENSES = "expenses"
        private const val COLUMN_ID = "id"
        private const val COLUMN_AMOUNT = "amount"
        fun formatCategoryLabel(name: String): String =
            name.trim().split(Regex("\\s+")).joinToString(" ") { word ->
                word.replaceFirstChar { it.uppercaseChar() }
            }

        private const val COLUMN_CATEGORY = "category"
        private const val COLUMN_PAYMENT_METHOD = "payment_method"
        private const val COLUMN_COMMENT = "comment"
        private const val COLUMN_EXPENSE_DATE = "expense_date"
        private const val COLUMN_CREATED_AT = "created_at"
        private const val COLUMN_UPDATED_AT = "updated_at"
        private const val COLUMN_TYPE = "type"

        private const val TABLE_CATEGORIES = "categories"
        private const val TABLE_INCOME_CATEGORIES = "income_categories"
        private const val TABLE_PAYMENT_METHODS = "payment_methods"
        private const val COLUMN_NAME = "name"

        val DEFAULT_CATEGORIES = listOf(
            "Food & Dining",
            "Shopping",
            "Transport",
            "Bills & Utilities",
            "Entertainment",
            "Health & Wellness",
            "Investment",
            "General"
        )

        val DEFAULT_INCOME_CATEGORIES = listOf(
            "Salary",
            "Freelance",
            "Investments",
            "Refund / Cashback",
            "Rental Income",
            "Gifts",
            "Other Income"
        )

        val DEFAULT_PAYMENT_METHODS = listOf(
            "UPI",
            "Card",
            "Cash",
            "Transfer"
        )
    }

    override fun onCreate(db: SQLiteDatabase) {
        val createTableQuery = ("CREATE TABLE $TABLE_EXPENSES ("
                + "$COLUMN_ID INTEGER PRIMARY KEY AUTOINCREMENT, "
                + "$COLUMN_AMOUNT REAL NOT NULL, "
                + "$COLUMN_CATEGORY TEXT NOT NULL, "
                + "$COLUMN_PAYMENT_METHOD TEXT NOT NULL, "
                + "$COLUMN_COMMENT TEXT, "
                + "$COLUMN_EXPENSE_DATE INTEGER NOT NULL, "
                + "$COLUMN_CREATED_AT INTEGER NOT NULL, "
                + "$COLUMN_UPDATED_AT INTEGER NOT NULL, "
                + "$COLUMN_TYPE TEXT NOT NULL DEFAULT 'expense')")
        
        db.execSQL(createTableQuery)

        // Create indexes
        db.execSQL("CREATE INDEX idx_expense_date ON $TABLE_EXPENSES($COLUMN_EXPENSE_DATE)")
        db.execSQL("CREATE INDEX idx_category ON $TABLE_EXPENSES($COLUMN_CATEGORY)")
        db.execSQL("CREATE INDEX idx_payment_method ON $TABLE_EXPENSES($COLUMN_PAYMENT_METHOD)")
        db.execSQL("CREATE INDEX idx_expense_type ON $TABLE_EXPENSES($COLUMN_TYPE)")

        ensureMetaTables(db)
    }

    override fun onOpen(db: SQLiteDatabase) {
        super.onOpen(db)
        ensureMetaTables(db)
    }

    private fun ensureMetaTables(db: SQLiteDatabase) {
        val columns = db.rawQuery("PRAGMA table_info(expenses)", null).use { cursor ->
            buildSet { while (cursor.moveToNext()) add(cursor.getString(1)) }
        }
        if ("family_hidden" !in columns) db.execSQL("ALTER TABLE expenses ADD COLUMN family_hidden INTEGER NOT NULL DEFAULT 0")
        if ("receipt_url" !in columns) db.execSQL("ALTER TABLE expenses ADD COLUMN receipt_url TEXT")
        try {
            db.execSQL("ALTER TABLE $TABLE_EXPENSES ADD COLUMN $COLUMN_TYPE TEXT NOT NULL DEFAULT 'expense'")
        } catch (_: Exception) {}

        db.execSQL("CREATE TABLE IF NOT EXISTS $TABLE_CATEGORIES ($COLUMN_ID INTEGER PRIMARY KEY AUTOINCREMENT, $COLUMN_NAME TEXT UNIQUE NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS $TABLE_INCOME_CATEGORIES ($COLUMN_ID INTEGER PRIMARY KEY AUTOINCREMENT, $COLUMN_NAME TEXT UNIQUE NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS $TABLE_PAYMENT_METHODS ($COLUMN_ID INTEGER PRIMARY KEY AUTOINCREMENT, $COLUMN_NAME TEXT UNIQUE NOT NULL)")

        // Seed default categories if empty
        val catCursor = db.rawQuery("SELECT COUNT(*) FROM $TABLE_CATEGORIES", null)
        var catCount = 0
        if (catCursor.moveToFirst()) {
            catCount = catCursor.getInt(0)
        }
        catCursor.close()

        if (catCount == 0) {
            for (cat in DEFAULT_CATEGORIES) {
                val cv = ContentValues().apply { put(COLUMN_NAME, cat) }
                db.insertWithOnConflict(TABLE_CATEGORIES, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
            }
        }

        // Seed default income categories if empty
        val incCursor = db.rawQuery("SELECT COUNT(*) FROM $TABLE_INCOME_CATEGORIES", null)
        var incCount = 0
        if (incCursor.moveToFirst()) {
            incCount = incCursor.getInt(0)
        }
        incCursor.close()

        if (incCount == 0) {
            for (cat in DEFAULT_INCOME_CATEGORIES) {
                val cv = ContentValues().apply { put(COLUMN_NAME, cat) }
                db.insertWithOnConflict(TABLE_INCOME_CATEGORIES, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
            }
        }

        // Seed default payment methods if empty
        val pmCursor = db.rawQuery("SELECT COUNT(*) FROM $TABLE_PAYMENT_METHODS", null)
        var pmCount = 0
        if (pmCursor.moveToFirst()) {
            pmCount = pmCursor.getInt(0)
        }
        pmCursor.close()

        if (pmCount == 0) {
            for (pm in DEFAULT_PAYMENT_METHODS) {
                val cv = ContentValues().apply { put(COLUMN_NAME, pm) }
                db.insertWithOnConflict(TABLE_PAYMENT_METHODS, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
            }
        }

        // Backfill any custom categories from existing expenses into meta tables
        try {
            db.execSQL(
                "INSERT OR IGNORE INTO $TABLE_INCOME_CATEGORIES ($COLUMN_NAME) " +
                "SELECT DISTINCT TRIM($COLUMN_CATEGORY) FROM $TABLE_EXPENSES " +
                "WHERE $COLUMN_TYPE = 'income' AND $COLUMN_CATEGORY IS NOT NULL AND TRIM($COLUMN_CATEGORY) != ''"
            )
        } catch (_: Exception) {}

        try {
            db.execSQL(
                "INSERT OR IGNORE INTO $TABLE_CATEGORIES ($COLUMN_NAME) " +
                "SELECT DISTINCT TRIM($COLUMN_CATEGORY) FROM $TABLE_EXPENSES " +
                "WHERE ($COLUMN_TYPE IS NULL OR $COLUMN_TYPE != 'income') AND $COLUMN_CATEGORY IS NOT NULL AND TRIM($COLUMN_CATEGORY) != ''"
            )
        } catch (_: Exception) {}
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Upgrade logic if needed in the future
    }

    fun insertExpense(
        amount: Double,
        category: String,
        paymentMethod: String,
        comment: String?,
        expenseDate: Long = System.currentTimeMillis(),
        type: String = "expense",
        sms: Boolean = false,
        reference: String? = null
    ): Long {
        val db = this.writableDatabase
        val values = ContentValues()
        val currentTime = System.currentTimeMillis()
        val normalizedType = if (type.equals("income", ignoreCase = true)) "income" else "expense"
        
        values.put(COLUMN_AMOUNT, amount)
        values.put(COLUMN_CATEGORY, category)
        values.put(COLUMN_PAYMENT_METHOD, paymentMethod)
        values.put(COLUMN_COMMENT, comment)
        values.put(COLUMN_EXPENSE_DATE, expenseDate)
        values.put(COLUMN_CREATED_AT, currentTime)
        values.put(COLUMN_UPDATED_AT, currentTime)
        values.put(COLUMN_TYPE, normalizedType)

        val owner = pickerPrefs.getString("flutter.alerts.owner", null)
        if (!sms || normalizedType != "expense" || owner == null) {
            val id = db.insert(TABLE_EXPENSES, null, values)
            db.close()
            return id
        }
        val paise = Math.round(amount * 100)
        db.beginTransaction()
        try {
            db.execSQL("CREATE TABLE IF NOT EXISTS bank_alert_index (owner TEXT NOT NULL, paise INTEGER NOT NULL, ref TEXT, occurred INTEGER NOT NULL, source TEXT NOT NULL, recorded INTEGER NOT NULL)")
            db.delete("bank_alert_index", "recorded < ?", arrayOf((currentTime - 8 * 86400000L).toString()))
            var uncertain = false
            db.rawQuery("SELECT ref, occurred, source FROM bank_alert_index WHERE owner=? AND paise=?",
                arrayOf(owner, paise.toString())).use { rows ->
                while (rows.moveToNext()) {
                    val previous = rows.getString(0)
                    if (reference != null && previous == reference) return -2L
                    if (rows.getString(2) == "gmail" && (previous == null || reference == null) &&
                        kotlin.math.abs(rows.getLong(1) - expenseDate) <= 900000L) uncertain = true
                }
            }
            if (uncertain && pickerPrefs.getBoolean("flutter.gmail.enabled.$owner", false)) {
                // Offer a possible second payment for manual review instead of inserting it twice.
                val saved = pickerPrefs.edit().putString("flutter.sms.review.$owner.$expenseDate",
                    "$paise:${reference.orEmpty()}").commit()
                if (saved) return -2L
            }
            if (owner != pickerPrefs.getString("flutter.alerts.owner", null)) return -2L
            val id = db.insertOrThrow(TABLE_EXPENSES, null, values)
            db.execSQL("INSERT INTO bank_alert_index(owner,paise,ref,occurred,source,recorded) VALUES(?,?,?,?,'sms',?)",
                arrayOf<Any?>(owner, paise, reference, expenseDate, currentTime))
            db.setTransactionSuccessful()
            return id
        } finally {
            db.endTransaction()
            db.close()
        }
    }

    fun deleteExpense(id: Long, date: Long, fromSms: Boolean, digest: String?): Int {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val args = arrayOf(id.toString(), date.toString())
            val where = "$COLUMN_ID = ? AND $COLUMN_EXPENSE_DATE = ?"
            val owner = pickerPrefs.getString("flutter.alerts.owner", null)
            db.query(TABLE_EXPENSES, arrayOf(COLUMN_CREATED_AT, COLUMN_AMOUNT, COLUMN_TYPE),
                where, args, null, null, null).use { row ->
                if (!row.moveToFirst()) return 0
                val created = row.getLong(0)
                val now = System.currentTimeMillis()
                if (owner != null) {
                    if (fromSms && row.getString(2) == "expense") {
                        val edit = pickerPrefs.edit()
                        val prefix = "flutter.sms.discard."
                        pickerPrefs.all.keys.filter { it.startsWith(prefix) }.sortedDescending()
                            .forEachIndexed { index, key ->
                                val time = key.substringAfterLast('.').toLongOrNull() ?: 0L
                                if (index >= 199 || now - time > 8 * 86400000L) edit.remove(key)
                            }
                        val paise = Math.round(row.getDouble(1) * 100)
                        edit.putString("$prefix$owner.$created", "$paise:$date:${digest.orEmpty()}").commit()
                    }
                    if (pickerPrefs.getString("flutter.personal_expenses_hydrated_uid_v1", null) == owner) {
                        db.execSQL("CREATE TABLE IF NOT EXISTS deleted_expense_tombstones (created_at INTEGER PRIMARY KEY, cloud_id INTEGER, user_id TEXT, deleted_at INTEGER NOT NULL)")
                        db.execSQL("INSERT OR REPLACE INTO deleted_expense_tombstones(created_at,user_id,deleted_at) VALUES (?,?,?)",
                            arrayOf<Any>(created, owner, now))
                    }
                }
            }
            val count = db.delete(TABLE_EXPENSES, where, args)
            db.setTransactionSuccessful()
            return count
        } finally {
            db.endTransaction()
            db.close()
        }
    }

    fun matchesSms(id: Long, date: Long): Boolean =
        readableDatabase.rawQuery(
            "SELECT 1 FROM $TABLE_EXPENSES WHERE $COLUMN_ID = ? AND $COLUMN_EXPENSE_DATE = ? AND $COLUMN_CREATED_AT = $COLUMN_UPDATED_AT",
            arrayOf(id.toString(), date.toString())
        ).use { it.moveToFirst() }

    fun updateExpense(
        id: Long,
        amount: Double,
        category: String,
        paymentMethod: String,
        comment: String?,
        expenseDate: Long,
        type: String = "expense", originalDate: Long,
        hidden: Boolean? = null, receipt: String? = null
    ): Int {
        val db = this.writableDatabase
        val normalizedType = if (type.equals("income", ignoreCase = true)) "income" else "expense"
        val values = ContentValues().apply {
            put(COLUMN_AMOUNT, amount)
            put(COLUMN_CATEGORY, category)
            put(COLUMN_PAYMENT_METHOD, paymentMethod)
            put(COLUMN_COMMENT, comment)
            put(COLUMN_EXPENSE_DATE, expenseDate)
            put(COLUMN_UPDATED_AT, System.currentTimeMillis())
            put(COLUMN_TYPE, normalizedType)
            hidden?.let { put("family_hidden", if (it) 1 else 0) }
            receipt?.let { put("receipt_url", it) }
        }
        val count = db.update(TABLE_EXPENSES, values, "$COLUMN_ID = ? AND $COLUMN_EXPENSE_DATE = ? AND $COLUMN_CREATED_AT = $COLUMN_UPDATED_AT", arrayOf(id.toString(), originalDate.toString()))
        db.close()
        Log.d("DatabaseHelper", "Updated expense: ID=$id, count=$count, type=$normalizedType")
        return count
    }

    fun getExpenseType(id: Long): String {
        val db = this.readableDatabase
        var type = "expense"
        try {
            val cursor = db.query(TABLE_EXPENSES, arrayOf(COLUMN_TYPE), "$COLUMN_ID = ?", arrayOf(id.toString()), null, null, null)
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(COLUMN_TYPE)
                if (idx != -1 && !cursor.isNull(idx)) {
                    type = cursor.getString(idx)
                }
            }
            cursor.close()
        } catch (e: Exception) {
            Log.e("DatabaseHelper", "Error getting expense type for $id: ${e.message}")
        } finally {
            db.close()
        }
        return type
    }

    fun categoryLabel(name: String?, categories: List<String>, type: String): String {
        val requested = formatCategoryLabel(name.orEmpty())
        val fallback = if (type == "income") "Other Income" else "General"
        return categories.firstOrNull { it.equals(requested, ignoreCase = true) }
            ?: categories.firstOrNull { it.equals(fallback, ignoreCase = true) }
            ?: categories.firstOrNull()
            ?: fallback
    }

    private val pickerPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun rankedOptions(kind: String, labels: List<String>): List<String> {
        val active = pickerPrefs.getString("flutter.picker.active", null)
        val disabled = runCatching {
            val json = org.json.JSONArray(pickerPrefs.getString("flutter.$active", "[]"))
            (0 until json.length()).map { json.getString(it) }.toSet()
        }.getOrDefault(emptySet())
        val field = if (kind == "payment") COLUMN_PAYMENT_METHOD else COLUMN_CATEGORY
        val filter = when (kind) {
            "payment" -> ""
            "income" -> "WHERE type = 'income'"
            else -> "WHERE type IS NULL OR type != 'income'"
        }
        val counts = mutableMapOf<String, Long>()
        readableDatabase.rawQuery("SELECT lower(trim($field)), count(*) FROM expenses $filter GROUP BY lower(trim($field))", null).use {
            while (it.moveToNext()) if (!it.isNull(0)) counts[it.getString(0)] = it.getLong(1)
        }
        val ranked = labels.distinctBy { it.trim().lowercase() }.sortedWith(
            compareByDescending<String> { counts[it.trim().lowercase()] ?: 0L })
        return ranked.filterNot { "$kind:${it.trim().lowercase()}" in disabled }.ifEmpty { ranked.take(1) }
    }

    fun getCategories(): List<String> {
        val list = mutableListOf<String>()
        val db = this.writableDatabase
        try {
            val cursor = db.query(TABLE_CATEGORIES, arrayOf(COLUMN_NAME), null, null, null, null, "$COLUMN_ID ASC")
            while (cursor.moveToNext()) {
                val cat = cursor.getString(0)?.let(::formatCategoryLabel)
                if (!cat.isNullOrEmpty() && !list.any { it.equals(cat, ignoreCase = true) }) {
                    list.add(cat)
                }
            }
            cursor.close()

            // Also dynamically query any custom categories present in the expenses table
            val expCursor = db.rawQuery(
                "SELECT DISTINCT TRIM($COLUMN_CATEGORY) FROM $TABLE_EXPENSES WHERE ($COLUMN_TYPE IS NULL OR $COLUMN_TYPE != 'income') AND $COLUMN_CATEGORY IS NOT NULL AND TRIM($COLUMN_CATEGORY) != ''",
                null
            )
            while (expCursor.moveToNext()) {
                val cat = expCursor.getString(0)?.let(::formatCategoryLabel)
                if (!cat.isNullOrEmpty() && !list.any { it.equals(cat, ignoreCase = true) }) {
                    list.add(cat)
                    val cv = ContentValues().apply { put(COLUMN_NAME, cat) }
                    db.insertWithOnConflict(TABLE_CATEGORIES, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
                }
            }
            expCursor.close()
        } catch (e: Exception) {
            Log.e("DatabaseHelper", "Error getting categories: ${e.message}")
        } finally {
            db.close()
        }
        return rankedOptions("expense", if (list.isEmpty()) DEFAULT_CATEGORIES.toMutableList() else list)
    }

    fun getIncomeCategories(): List<String> {
        val list = mutableListOf<String>()
        val db = this.writableDatabase
        try {
            val cursor = db.query(TABLE_INCOME_CATEGORIES, arrayOf(COLUMN_NAME), null, null, null, null, "$COLUMN_ID ASC")
            while (cursor.moveToNext()) {
                val cat = cursor.getString(0)?.let(::formatCategoryLabel)
                if (!cat.isNullOrEmpty() && !list.any { it.equals(cat, ignoreCase = true) }) {
                    list.add(cat)
                }
            }
            cursor.close()

            // Also dynamically query any custom income categories present in the expenses table
            val expCursor = db.rawQuery(
                "SELECT DISTINCT TRIM($COLUMN_CATEGORY) FROM $TABLE_EXPENSES WHERE $COLUMN_TYPE = 'income' AND $COLUMN_CATEGORY IS NOT NULL AND TRIM($COLUMN_CATEGORY) != ''",
                null
            )
            while (expCursor.moveToNext()) {
                val cat = expCursor.getString(0)?.let(::formatCategoryLabel)
                if (!cat.isNullOrEmpty() && !list.any { it.equals(cat, ignoreCase = true) }) {
                    list.add(cat)
                    val cv = ContentValues().apply { put(COLUMN_NAME, cat) }
                    db.insertWithOnConflict(TABLE_INCOME_CATEGORIES, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
                }
            }
            expCursor.close()
        } catch (e: Exception) {
            Log.e("DatabaseHelper", "Error getting income categories: ${e.message}")
        } finally {
            db.close()
        }
        return rankedOptions("income", if (list.isEmpty()) DEFAULT_INCOME_CATEGORIES.toMutableList() else list)
    }

    fun addIncomeCategory(name: String): Long {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return -1
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val id = db.insertWithOnConflict(TABLE_INCOME_CATEGORIES, null, values, SQLiteDatabase.CONFLICT_IGNORE)
        db.close()
        return id
    }

    fun updateIncomeCategory(oldName: String, newName: String): Int {
        val trimmed = newName.trim()
        if (trimmed.isEmpty() || trimmed == oldName) return 0
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val count = db.update(TABLE_INCOME_CATEGORIES, values, "$COLUMN_NAME = ?", arrayOf(oldName))
        val expValues = ContentValues().apply { put(COLUMN_CATEGORY, trimmed) }
        db.update(TABLE_EXPENSES, expValues, "$COLUMN_CATEGORY = ? AND $COLUMN_TYPE = 'income'", arrayOf(oldName))
        db.close()
        return count
    }

    fun deleteIncomeCategory(name: String): Int {
        val db = this.writableDatabase
        val count = db.delete(TABLE_INCOME_CATEGORIES, "$COLUMN_NAME = ?", arrayOf(name))
        db.close()
        return count
    }

    fun addCategory(name: String): Long {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return -1
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val id = db.insertWithOnConflict(TABLE_CATEGORIES, null, values, SQLiteDatabase.CONFLICT_IGNORE)
        db.close()
        return id
    }

    fun getPaymentMethods(): List<String> {
        val list = mutableListOf<String>()
        val db = this.readableDatabase
        val cursor = db.query(TABLE_PAYMENT_METHODS, arrayOf(COLUMN_NAME), null, null, null, null, "$COLUMN_ID ASC")
        while (cursor.moveToNext()) {
            list.add(cursor.getString(0))
        }
        cursor.close()
        db.close()
        return rankedOptions("payment", if (list.isEmpty()) DEFAULT_PAYMENT_METHODS else list)
    }

    fun addPaymentMethod(name: String): Long {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return -1
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val id = db.insertWithOnConflict(TABLE_PAYMENT_METHODS, null, values, SQLiteDatabase.CONFLICT_IGNORE)
        db.close()
        return id
    }

    fun updateCategory(oldName: String, newName: String): Int {
        val trimmed = newName.trim()
        if (trimmed.isEmpty() || trimmed == oldName) return 0
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val count = db.update(TABLE_CATEGORIES, values, "$COLUMN_NAME = ?", arrayOf(oldName))
        val expValues = ContentValues().apply { put(COLUMN_CATEGORY, trimmed) }
        db.update(TABLE_EXPENSES, expValues, "$COLUMN_CATEGORY = ?", arrayOf(oldName))
        db.close()
        return count
    }

    fun updatePaymentMethod(oldName: String, newName: String): Int {
        val trimmed = newName.trim()
        if (trimmed.isEmpty() || trimmed == oldName) return 0
        val db = this.writableDatabase
        val values = ContentValues().apply { put(COLUMN_NAME, trimmed) }
        val count = db.update(TABLE_PAYMENT_METHODS, values, "$COLUMN_NAME = ?", arrayOf(oldName))
        val expValues = ContentValues().apply { put(COLUMN_PAYMENT_METHOD, trimmed) }
        db.update(TABLE_EXPENSES, expValues, "$COLUMN_PAYMENT_METHOD = ?", arrayOf(oldName))
        db.close()
        return count
    }

    data class RecentExpenseItem(
        val id: Long,
        val category: String,
        val amount: Double,
        val paymentMethod: String,
        val expenseDate: Long
    )

    fun getTodayTotal(): Double {
        val calendar = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 0)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
        }
        val startOfDay = calendar.timeInMillis
        calendar.add(java.util.Calendar.DAY_OF_YEAR, 1)
        val endOfDay = calendar.timeInMillis

        val db = this.readableDatabase
        val cursor = db.rawQuery(
            "SELECT SUM($COLUMN_AMOUNT) FROM $TABLE_EXPENSES WHERE $COLUMN_EXPENSE_DATE >= ? AND $COLUMN_EXPENSE_DATE < ? AND ($COLUMN_TYPE IS NULL OR $COLUMN_TYPE != 'income')",
            arrayOf(startOfDay.toString(), endOfDay.toString())
        )
        var total = 0.0
        if (cursor.moveToFirst()) {
            total = cursor.getDouble(0)
        }
        cursor.close()
        db.close()
        return total
    }

    fun getMonthTotal(): Double {
        val calendar = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.DAY_OF_MONTH, 1)
            set(java.util.Calendar.HOUR_OF_DAY, 0)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
        }
        val startOfMonth = calendar.timeInMillis
        calendar.add(java.util.Calendar.MONTH, 1)
        val endOfMonth = calendar.timeInMillis

        val db = this.readableDatabase
        val cursor = db.rawQuery(
            "SELECT SUM($COLUMN_AMOUNT) FROM $TABLE_EXPENSES WHERE $COLUMN_EXPENSE_DATE >= ? AND $COLUMN_EXPENSE_DATE < ? AND ($COLUMN_TYPE IS NULL OR $COLUMN_TYPE != 'income')",
            arrayOf(startOfMonth.toString(), endOfMonth.toString())
        )
        var total = 0.0
        if (cursor.moveToFirst()) {
            total = cursor.getDouble(0)
        }
        cursor.close()
        db.close()
        return total
    }

    fun getRecentExpenses(limit: Int = 3): List<RecentExpenseItem> {
        val list = mutableListOf<RecentExpenseItem>()
        val db = this.readableDatabase
        val cursor = db.query(
            TABLE_EXPENSES,
            arrayOf(COLUMN_ID, COLUMN_CATEGORY, COLUMN_AMOUNT, COLUMN_PAYMENT_METHOD, COLUMN_EXPENSE_DATE),
            null,
            null,
            null,
            null,
            "$COLUMN_EXPENSE_DATE DESC",
            limit.toString()
        )
        while (cursor.moveToNext()) {
            list.add(
                RecentExpenseItem(
                    id = cursor.getLong(0),
                    category = cursor.getString(1),
                    amount = cursor.getDouble(2),
                    paymentMethod = cursor.getString(3),
                    expenseDate = cursor.getLong(4)
                )
            )
        }
        cursor.close()
        db.close()
        return list
    }
}

