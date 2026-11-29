import Foundation
import ManagedSettings
import FamilyControls

/// Target: FocusGuardShieldActionfinal class ShieldActionExtension: ShieldActionDelegate {
    private let store = ManagedSettingsStore(named: .focusGuardDaily)

    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        // Si la app pertenece a los tokens protegidos o fue marcada para rescate, la removemos del escudo
        let current = store.shield.applications ?? []
        let protected = SharedFocusStore.shared.loadProtectedWhitelistSelection().applicationTokens
        if protected.contains(application) {
            var updated = current
            updated.remove(application)
            store.shield.applications = updated.isEmpty ? nil : updated
            completionHandler(.defer)
            return
        }

        completionHandler(.close)
    }
}
