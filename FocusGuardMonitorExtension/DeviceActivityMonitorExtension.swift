import Foundation
import DeviceActivity
import ManagedSettings
import FamilyControls

/// Extensión de sistema ejecutada en segundo plano por iOS, incluso si FocusGuard fue cerrada.
/// Nota de Swift 6: mantén esta clase ligera (< 6 MB de RAM permitidos por iOS en extensiones).
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let store = ManagedSettingsStore(named: .focusGuardDaily)

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)

        let now = Date()
        let weekday = Calendar.current.component(.weekday, from: now)
        let isWorkday = (2...6).contains(weekday)

        // Regla 1: Solo de lunes a viernes
        guard isWorkday else {
            clearRestrictions()
            return
        }

        // Regla 2: Si el usuario no completó el check-in matutino hoy, NO activar bloqueo
        guard SharedFocusStore.shared.isConfirmedForToday(on: now) else {
            clearRestrictions()
            return
        }

        // Regla 3: Cargar selección diaria desde App Group y excluir la lista blanca permanente
        let dailySelection = SharedFocusStore.shared.loadDailySelection()
        let protectedTokens = SharedFocusStore.shared.loadProtectedWhitelistSelection().applicationTokens
        let allowedToBlock = SharedFocusStore.shared.filteredApplicationTokens(from: dailySelection)

        store.shield.applications = allowedToBlock.isEmpty ? nil : allowedToBlock

        if dailySelection.categoryTokens.isEmpty {
            store.shield.applicationCategories = nil
        } else {
            store.shield.applicationCategories = .specific(
                dailySelection.categoryTokens,
                except: protectedTokens
            )
        }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)

        // Desbloqueo automático total al llegar las 10:50 AM (ventana libre) o 01:25 PM (horario libre)
        clearRestrictions()
    }

    private func clearRestrictions() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.clearAllSettings()
    }
}
