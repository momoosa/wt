//
//  SubscriptionManager.swift
//  Momentum
//
//  Momentum Pro through StoreKit 2. `isSubscribed` follows what the App Store says the
//  person owns; nothing in the app can switch it on by itself.
//

import SwiftUI
import StoreKit
import MomentumKit
import OSLog

/// Must match the subscriptions set up in App Store Connect (and Momentum.storekit,
/// which stands in for them when running from Xcode).
enum ProProduct {
    static let monthly = "com.moosa.momentum.pro.monthly"
    static let yearly = "com.moosa.momentum.pro.yearly"
    static let all = [monthly, yearly]
}

@MainActor
@Observable
final class SubscriptionManager {
    static let shared = SubscriptionManager()
    
    /// The last known answer, so Pro features don't flash locked at launch or offline.
    private static let cacheKey = "v2.proEntitled"
    
    private var entitled = UserDefaults.standard.bool(forKey: cacheKey)
    @ObservationIgnored private var listener: Task<Void, Never>?
    
    #if DEBUG
    /// Settings → Premium Subscribed, for testing without buying.
    var debugOverride = UserDefaults.standard.bool(forKey: "isSubscribed") {
        didSet { UserDefaults.standard.set(debugOverride, forKey: "isSubscribed") }
    }
    var isSubscribed: Bool { entitled || debugOverride }
    #else
    var isSubscribed: Bool { entitled }
    #endif
    
    /// Call once at launch: renewals, refunds and Ask to Buy approvals arrive here.
    func start() {
        guard listener == nil else { return }
        listener = Task {
            await refresh()
            for await update in StoreKit.Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                await refresh()
                await transaction.finish()
            }
        }
    }
    
    /// Asks the App Store what is active right now. Refunded and expired ones aren't listed.
    func refresh() async {
        var owned = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               ProProduct.all.contains(transaction.productID), transaction.revocationDate == nil {
                owned = true
            }
        }
        entitled = owned
        UserDefaults.standard.set(owned, forKey: Self.cacheKey)
    }
    
    /// Unlocks after a verified purchase, then marks it delivered.
    func complete(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = result else {
            AppLogger.app.error("Purchase could not be verified")
            return
        }
        await refresh()
        // The list can lag a moment behind a purchase; the verified receipt is proof enough.
        if ProProduct.all.contains(transaction.productID), transaction.revocationDate == nil,
           transaction.expirationDate.map({ $0 > .now }) ?? true {
            entitled = true
            UserDefaults.standard.set(true, forKey: Self.cacheKey)
        }
        await transaction.finish()
    }
}
