import Foundation
import SwiftUI
import FamilyControls
import DeviceActivity
import ManagedSettings

enum FocusPhase: String, Sendable {
    case preMorning
    case block1
    case breakWindow
    case block2
    case freeAfterHours
    case weekend
}

struct FocusScheduleStatus: Sendable {
    let phase: FocusPhase
    let isActivelyBlocked: Bool
    let isAwaitingManualCheckIn: Bool
    let badgeTitle: String
    let headline: String
    let subtitle: String
    let symbolName: String
    let accentColor: Color
    let dayLabel: String
    let nextTransitionTitle: String
    let secondsUntilNextTransition: TimeInterval

    var formattedCountdown: String {
        let total = max(0, Int(secondsUntilNextTransition))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}

@MainActor
@Observable
final class ScheduleManager {
    private(set) var authorizationStatus: AuthorizationStatus = .notDetermined
    private(set) var lastErrorMessage: String?

    private let center = DeviceActivityCenter()
    private let store = ManagedSettingsStore(named: .focusGuardDaily)
    private let calendar = Calendar.current

    // Días laborales: Lunes (2) a Viernes (6) en calendario gregoriano
    private let workWeekdays = [2, 3, 4, 5, 6]

    init() {
        self.authorizationStatus = AuthorizationCenter.shared.authorizationStatus
    }

    // MARK: - 1. Permisos del sistema

    func requestSystemAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            authorizationStatus = AuthorizationCenter.shared.authorizationStatus
            lastErrorMessage = nil
        } catch {
            authorizationStatus = AuthorizationCenter.shared.authorizationStatus
            lastErrorMessage = "No se pudo obtener autorización de Screen Time: \(error.localizedDescription)"
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
    }

    // MARK: - 2. Programación DeviceActivityCenter (Lunes a Viernes)

    func registerWeekdaySchedulesIfNeeded() {
        guard authorizationStatus == .approved else { return }

        // Limpia registros previos para evitar duplicados al actualizar
        center.stopMonitoring()

        for weekday in workWeekdays {
            // Bloqueo 1: 08:00 AM -> 10:50 AM
            let block1Schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: 8, minute: 0, weekday: weekday),
                intervalEnd: DateComponents(hour: 10, minute: 50, weekday: weekday),
                repeats: true
            )

            // Bloqueo 2: 11:20 AM -> 01:25 PM (13:25)
            let block2Schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: 11, minute: 20, weekday: weekday),
                intervalEnd: DateComponents(hour: 13, minute: 25, weekday: weekday),
                repeats: true
            )

            do {
                try center.startMonitoring(
                    DeviceActivityName("focusguard.block1.weekday.\(weekday)"),
                    during: block1Schedule
                )
                try center.startMonitoring(
                    DeviceActivityName("focusguard.block2.weekday.\(weekday)"),
                    during: block2Schedule
                )
            } catch {
                lastErrorMessage = "Error al programar horario laboral: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - 3. Sincronización inmediata en primer plano

    func syncCurrentState(at date: Date = Date()) {
        guard authorizationStatus == .approved else { return }

        let status = evaluateStatus(at: date)
        if status.isActivelyBlocked {
            applyShieldsFromSharedStore()
        } else {
            clearAllShields()
        }
    }

    func applyShieldsFromSharedStore() {
        let selection = SharedFocusStore.shared.loadDailySelection()
        let filteredApps = SharedFocusStore.shared.filteredApplicationTokens(from: selection)
        let protectedApps = SharedFocusStore.shared.loadProtectedWhitelistSelection().applicationTokens

        store.shield.applications = filteredApps.isEmpty ? nil : filteredApps

        if selection.categoryTokens.isEmpty {
            store.shield.applicationCategories = nil
        } else {
            // Excluye explícitamente la lista blanca de cualquier categoría bloqueada
            store.shield.applicationCategories = .specific(
                selection.categoryTokens,
                except: protectedApps
            )
        }
    }

    func clearAllShields() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.clearAllSettings()
    }

    // MARK: - 4. Evaluación de horario y cuenta regresiva

    func isWeekday(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        return workWeekdays.contains(weekday)
    }

    func evaluateStatus(at date: Date) -> FocusScheduleStatus {
        let weekday = calendar.component(.weekday, from: date)
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let totalMinutes = hour * 60 + minute
        let isConfirmedToday = SharedFocusStore.shared.isConfirmedForToday(on: date)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "EEE d MMM"
        let dayLabel = formatter.string(from: date).capitalized

        guard workWeekdays.contains(weekday) else {
            let nextMonday8AM = nextWeekdayStart(after: date)
            return FocusScheduleStatus(
                phase: .weekend,
                isActivelyBlocked: false,
                isAwaitingManualCheckIn: false,
                badgeTitle: "Libre · Fin de semana",
                headline: "Sin bloqueos programados",
                subtitle: "El horario estricto opera solo de lunes a viernes.",
                symbolName: "sun.max.fill",
                accentColor: .green,
                dayLabel: dayLabel,
                nextTransitionTitle: "Lunes · Check-in 06:00 AM",
                secondsUntilNextTransition: max(0, nextMonday8AM.timeIntervalSince(date))
            )
        }

        // Bloqueo 1: 08:00 (480) ..< 10:50 (650)
        if totalMinutes >= 480 && totalMinutes < 650 {
            let target = todayAt(hour: 10, minute: 50, base: date)
            if isConfirmedToday {
                return FocusScheduleStatus(
                    phase: .block1,
                    isActivelyBlocked: true,
                    isAwaitingManualCheckIn: false,
                    badgeTitle: "Bloqueado · Bloque 1",
                    headline: "Enfoque activo",
                    subtitle: "Las apps seleccionadas están bloqueadas hasta las 10:50 AM.",
                    symbolName: "lock.shield.fill",
                    accentColor: .red,
                    dayLabel: dayLabel,
                    nextTransitionTitle: "Ventana libre a las 10:50 AM",
                    secondsUntilNextTransition: target.timeIntervalSince(date)
                )
            } else {
                return FocusScheduleStatus(
                    phase: .block1,
                    isActivelyBlocked: false,
                    isAwaitingManualCheckIn: true,
                    badgeTitle: "Pendiente · Check-in requerido",
                    headline: "Bloqueo pausado",
                    subtitle: "Confirmación matutina pendiente. Confirma tus apps para iniciar el Bloque 1.",
                    symbolName: "exclamationmark.triangle.fill",
                    accentColor: .orange,
                    dayLabel: dayLabel,
                    nextTransitionTitle: "Fin del Bloque 1 a las 10:50 AM",
                    secondsUntilNextTransition: target.timeIntervalSince(date)
                )
            }
        }

        // Ventana libre: 10:50 (650) ..< 11:20 (680)
        if totalMinutes >= 650 && totalMinutes < 680 {
            let target = todayAt(hour: 11, minute: 20, base: date)
            return FocusScheduleStatus(
                phase: .breakWindow,
                isActivelyBlocked: false,
                isAwaitingManualCheckIn: !isConfirmedToday,
                badgeTitle: "Libre · Ventana de descanso",
                headline: "Desbloqueo total activo",
                subtitle: "Descanso de 30 minutos entre bloques de enfoque.",
                symbolName: "cup.and.saucer.fill",
                accentColor: .green,
                dayLabel: dayLabel,
                nextTransitionTitle: "Inicio de Bloqueo 2 a las 11:20 AM",
                secondsUntilNextTransition: target.timeIntervalSince(date)
            )
        }

        // Bloqueo 2: 11:20 (680) ..< 13:25 (805)
        if totalMinutes >= 680 && totalMinutes < 805 {
            let target = todayAt(hour: 13, minute: 25, base: date)
            if isConfirmedToday {
                return FocusScheduleStatus(
                    phase: .block2,
                    isActivelyBlocked: true,
                    isAwaitingManualCheckIn: false,
                    badgeTitle: "Bloqueado · Bloque 2",
                    headline: "Enfoque activo",
                    subtitle: "Las apps seleccionadas están bloqueadas hasta la 01:25 PM.",
                    symbolName: "lock.shield.fill",
                    accentColor: .red,
                    dayLabel: dayLabel,
                    nextTransitionTitle: "Horario libre a la 01:25 PM",
                    secondsUntilNextTransition: target.timeIntervalSince(date)
                )
            } else {
                return FocusScheduleStatus(
                    phase: .block2,
                    isActivelyBlocked: false,
                    isAwaitingManualCheckIn: true,
                    badgeTitle: "Pendiente · Check-in requerido",
                    headline: "Bloqueo pausado",
                    subtitle: "Aún no confirmas tu lista de hoy. Selecciona apps para activar el Bloque 2.",
                    symbolName: "exclamationmark.triangle.fill",
                    accentColor: .orange,
                    dayLabel: dayLabel,
                    nextTransitionTitle: "Horario libre a la 01:25 PM",
                    secondsUntilNextTransition: target.timeIntervalSince(date)
                )
            }
        }

        // Pre-mañana (00:00 ..< 08:00)
        if totalMinutes < 480 {
            let target = todayAt(hour: 8, minute: 0, base: date)
            return FocusScheduleStatus(
                phase: .preMorning,
                isActivelyBlocked: false,
                isAwaitingManualCheckIn: !isConfirmedToday,
                badgeTitle: "Libre · Mañana",
                headline: isConfirmedToday ? "Listo para las 08:00 AM" : "Completa tu check-in matutino",
                subtitle: isConfirmedToday
                    ? "Tu selección está guardada. El Bloqueo 1 iniciará a las 08:00 AM."
                    : "Elige tus apps antes de las 08:00 AM para activar el Bloqueo 1 automáticamente.",
                symbolName: isConfirmedToday ? "checkmark.circle.fill" : "bell.badge.fill",
                accentColor: isConfirmedToday ? .green : .orange,
                dayLabel: dayLabel,
                nextTransitionTitle: "Inicio de Bloqueo 1 a las 08:00 AM",
                secondsUntilNextTransition: target.timeIntervalSince(date)
            )
        }

        // Horario libre después de 13:25
        let nextDay8AM = nextWeekdayStart(after: date)
        return FocusScheduleStatus(
            phase: .freeAfterHours,
            isActivelyBlocked: false,
            isAwaitingManualCheckIn: false,
            badgeTitle: "Libre · Resto del día",
            headline: "Desbloqueo total activo",
            subtitle: "Jornada de enfoque completada. Libre hasta el próximo día hábil.",
            symbolName: "checkmark.seal.fill",
            accentColor: .green,
            dayLabel: dayLabel,
            nextTransitionTitle: "Próximo bloque laboral 08:00 AM",
            secondsUntilNextTransition: max(0, nextDay8AM.timeIntervalSince(date))
        )
    }

    private func todayAt(hour: Int, minute: Int, base: Date) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: base)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps) ?? base
    }

    private func nextWeekdayStart(after date: Date) -> Date {
        var candidate = calendar.date(byAdding: .day, value: 1, to: date) ?? date
        while !workWeekdays.contains(calendar.component(.weekday, from: candidate)) {
            candidate = calendar.date(byAdding: .day, value: 1, to: candidate) ?? candidate
        }
        return todayAt(hour: 8, minute: 0, base: candidate)
    }
}
