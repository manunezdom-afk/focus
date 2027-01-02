import Foundation
#if FOCUS_PLUS
import StoreKit
#endif
import UIKit

/// El App Store visto desde Focus Plus. En las pruebas y en los ejemplos se cambia por uno de mentira.
struct PlusShop: Sendable {
    /// Una compra firmada por Apple. Hasta que se llama a `finish`, el iPhone la vuelve a entregar: recién se llama cuando la cuenta ya la tiene.
    struct Receipt: Sendable {
        let signed: String
        var finish: @Sendable () async -> Void = {}
    }
    enum Outcome: Sendable {
        case bought(Receipt)
        /// Falta que alguien de la familia la apruebe, o que el banco la confirme.
        case waiting
        case cancelled
    }
    enum Problem: Error, Equatable { case offline, notAllowed, unavailable }

    var offers: @Sendable () async throws -> [PlusOffer]
    var buy: @Sendable (PlusOffer.Period, UUID) async throws -> Outcome
    /// Lo que la cuenta de Apple de este iPhone tiene comprado ahora.
    var owned: @Sendable () async -> [Receipt]
    /// Pregunta otra vez a Apple. Puede pedir la clave: solo cuando la persona lo toca.
    var restore: @Sendable () async throws -> Void
    /// Lo que pasa fuera de la página: se renovó, la aprobaron, o no alcanzó a quedar en la cuenta.
    var news: @Sendable () -> AsyncStream<Receipt>
    var renewal: @Sendable () async -> PlusRenewal?
}

/// `FOCUS_PLUS` está solo en la configuración de pruebas. Lo que se publica no lleva la compra mientras Focus Plus no esté en venta: Apple
/// rechaza una función apagada (regla 2.3.1). Para venderlo se agrega también a la de publicar. Ver «Para prenderla» en `PLUS.md`.
#if !FOCUS_PLUS
extension PlusShop {
    static let appStore = PlusShop(offers: { [] }, buy: { _, _ in throw Problem.unavailable }, owned: { [] }, restore: {},
                                   news: { AsyncStream { $0.finish() } }, renewal: { nil })
}
#else
extension PlusShop {
    static let appStore = PlusShop(
        offers: {
            let products = try await found()
            guard let month = products[.month], let year = products[.year] else { return [] }
            var offers: [PlusOffer] = []
            for (period, product) in [(PlusOffer.Period.year, year), (.month, month)] {
                let isYear = period == .year
                offers.append(PlusOffer(period: period, price: product.displayPrice, perMonth: isYear ? product.priceFormatStyle.format(product.price / 12) : nil,
                                        saving: isYear ? PlusOffer.saving(year: year.price, month: month.price) : nil, freeDays: await freeDays(product)))
            }
            return offers
        },
        buy: { period, account in
            guard let product = try await found()[period] else { throw Problem.unavailable }
            do {
                // Con la cuenta adentro, Apple sabe de quién es aunque Focus se cierre antes de contarlo.
                switch try await purchase(product, [.appAccountToken(account)]) {
                case .success(let result): return receipt(result).map(Outcome.bought) ?? .cancelled
                case .pending: return .waiting
                case .userCancelled: return .cancelled
                @unknown default: return .cancelled
                }
            } catch StoreKitError.userCancelled { return .cancelled }
            catch StoreKitError.networkError { throw Problem.offline }
            catch Product.PurchaseError.purchaseNotAllowed { throw Problem.notAllowed }
            catch { throw Problem.unavailable }
        },
        owned: {
            var receipts: [Receipt] = []
            for await result in Transaction.currentEntitlements { if let found = receipt(result) { receipts.append(found) } }
            return receipts
        },
        restore: {
            do { try await AppStore.sync() } catch StoreKitError.userCancelled { throw CancellationError() } catch StoreKitError.networkError { throw Problem.offline }
        },
        news: {
            AsyncStream { stream in
                let task = Task { for await result in Transaction.updates { if let found = receipt(result) { stream.yield(found) } } }
                stream.onTermination = { _ in task.cancel() }
            }
        },
        renewal: {
            guard let products = try? await found(), let statuses = try? await products.values.first?.subscription?.status else { return nil }
            for status in statuses where [.subscribed, .inGracePeriod, .inBillingRetryPeriod].contains(status.state) {
                guard case .verified(let info) = status.renewalInfo, case .verified(let transaction) = status.transaction else { continue }
                let next = products.values.first { $0.id == (info.autoRenewPreference ?? transaction.productID) }
                return PlusRenewal(renews: info.willAutoRenew, price: next?.displayPrice, isTrial: transaction.offerType == .introductory)
            }
            return nil
        })

    private static func found() async throws -> [PlusOffer.Period: Product] {
        do {
            let products = try await Product.products(for: PlusOffer.Period.allCases.map(\.productID))
            return Dictionary(products.compactMap { product in PlusOffer.Period.allCases.first { $0.productID == product.id }.map { ($0, product) } }, uniquingKeysWith: { first, _ in first })
        } catch StoreKitError.networkError { throw Problem.offline } catch { throw Problem.unavailable }
    }

    /// Solo lo que Apple firmó y es de Focus Plus. El servidor lo comprueba otra vez: lo que valga se decide allá.
    private static func receipt(_ result: VerificationResult<Transaction>) -> Receipt? {
        guard case .verified(let transaction) = result, PlusOffer.Period.allCases.contains(where: { $0.productID == transaction.productID }) else { return nil }
        return Receipt(signed: result.jwsRepresentation) { await transaction.finish() }
    }

    private static func freeDays(_ product: Product) async -> Int? {
        guard let subscription = product.subscription, let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
              await subscription.isEligibleForIntroOffer else { return nil }
        let days: Int
        switch offer.period.unit {
        case .day: days = 1
        case .week: days = 7
        case .month: days = 30
        case .year: days = 365
        @unknown default: return nil
        }
        return days * offer.period.value * offer.periodCount
    }

    /// La hoja de Apple sale en la ventana que la persona está mirando.
    @MainActor private static func purchase(_ product: Product, _ options: Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult {
        let scenes = UIApplication.shared.connectedScenes
        if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first { return try await product.purchase(confirmIn: scene, options: options) }
        return try await product.purchase(options: options)
    }
}
#endif
