package com.manav.expense.expense_tracker

import android.app.Activity
import com.android.billingclient.api.*
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class PlayCheckout(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "expencircle/play")
    private val products = listOf("personal_monthly","personal_yearly") + (1..4).map { "family_yearly_$it" }
    private val offers = mutableMapOf<String,Pair<ProductDetails,ProductDetails.SubscriptionOfferDetails>>()
    private var pending: MethodChannel.Result? = null
    private val client = BillingClient.newBuilder(activity)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .setListener { result, purchases ->
            activity.runOnUiThread {
                val reply = pending ?: return@runOnUiThread
                pending = null
                when (result.responseCode) {
                    BillingClient.BillingResponseCode.OK -> {
                        val purchase = purchases?.firstOrNull { it.products.any(products::contains) }
                        if (purchase?.purchaseState == Purchase.PurchaseState.PURCHASED)
                            reply.success(purchase.purchaseToken)
                        else reply.error("pending","Awaiting Google Play confirmation",null)
                    }
                    BillingClient.BillingResponseCode.USER_CANCELED -> reply.success(null)
                    else -> reply.error("play","Check Google Play purchases and restore access",null)
                }
            }
        }.build()

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method !in listOf("offers","purchase","restore")) {
                result.notImplemented()
            } else if (client.isReady) {
                execute(call,result)
            } else {
                client.startConnection(object: BillingClientStateListener {
                    override fun onBillingServiceDisconnected() {}
                    override fun onBillingSetupFinished(status: BillingResult) {
                        if (status.responseCode == BillingClient.BillingResponseCode.OK)
                            execute(call,result)
                        else result.error("unavailable","Google Play unavailable",null)
                    }
                })
            }
        }
    }

    private fun execute(call: io.flutter.plugin.common.MethodCall, reply: MethodChannel.Result) {
        when (call.method) {
            "offers" -> {
                val request = products.map {
                    QueryProductDetailsParams.Product.newBuilder().setProductId(it)
                        .setProductType(BillingClient.ProductType.SUBS).build()
                }
                client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(request).build()) { status, response ->
                    activity.runOnUiThread {
                        offers.clear()
                        if (status.responseCode != BillingClient.BillingResponseCode.OK) {
                            reply.error("catalog","Cannot load subscriptions",null)
                            return@runOnUiThread
                        }
                        for (product in response.productDetailsList) {
                            val offer = product.subscriptionOfferDetails?.singleOrNull {
                                it.offerId == null && it.basePlanId == "standard" &&
                                it.pricingPhases.pricingPhaseList.singleOrNull()?.billingPeriod ==
                                    (if (product.productId == "personal_monthly") "P1M" else "P1Y")
                            } ?: continue
                            val phase = offer.pricingPhases.pricingPhaseList.single()
                            if (phase.priceCurrencyCode == "INR" && phase.recurrenceMode == ProductDetails.RecurrenceMode.INFINITE_RECURRING)
                                offers[product.productId] = product to offer
                        }
                        reply.success(offers.mapValues { it.value.second.pricingPhases.pricingPhaseList.single().formattedPrice })
                    }
                }
            }
            "restore" -> client.queryPurchasesAsync(QueryPurchasesParams.newBuilder()
                .setProductType(BillingClient.ProductType.SUBS).build()) { status, purchases ->
                if (status.responseCode != BillingClient.BillingResponseCode.OK)
                    reply.error("restore","Play purchase lookup failed",null)
                else reply.success(purchases.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED &&
                    it.products.any(products::contains) }.map { it.purchaseToken })
            }
            "purchase" -> {
                val pair = offers[call.argument<String>("product")]
                val user = call.argument<String>("user")
                if (pending != null || pair == null || user.isNullOrEmpty()) {
                    reply.error("unavailable","Refresh membership before purchasing",null)
                    return
                }
                val hash = MessageDigest.getInstance("SHA-256").digest(user.toByteArray()).joinToString("") { "%02x".format(it) }
                val item = BillingFlowParams.ProductDetailsParams.newBuilder()
                    .setProductDetails(pair.first).setOfferToken(pair.second.offerToken).build()
                pending = reply
                val result = client.launchBillingFlow(activity, BillingFlowParams.newBuilder()
                    .setObfuscatedAccountId(hash).setProductDetailsParamsList(listOf(item)).build())
                if (result.responseCode != BillingClient.BillingResponseCode.OK && pending != null) {
                    pending = null
                    reply.error("checkout","Unable to open Google Play",null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pending = null
        client.endConnection()
    }
}
