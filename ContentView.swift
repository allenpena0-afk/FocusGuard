import SwiftUI
import FamilyControls
import ManagedSettings

@MainActor
struct ContentView: View {
    @Environment(ScheduleManager.self) private var scheduleManager
    @Environment(NotificationManager.self) private var notificationManager

    @State private var showMorningPicker = false
    @State private var showWhitelistLinker = false
    @State private var dailySelection = SharedFocusStore.shared.loadDailySelection()
    @State private var whitelistSelection = SharedFocusStore.shared.loadProtectedWhitelistSelection()
    @State private var whitelistWarningMessage: String?

    @State private var now = Date()
    private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if scheduleManager.authorizationStatus != .approved {
                    authorizationOnboardingView
                } else {
                    mainDashboardView
                }
            }
            .navigationTitle("FocusGuard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if scheduleManager.authorizationStatus == .approved {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showMorningPicker = true
                        } label: {
                            Label("Check-in", systemImage: "checklist")
                        }
                    }
                }
            }
        }
        .task {
            await scheduleManager.refreshAuthorizationStatus()
            if scheduleManager.authorizationStatus == .approved {
                scheduleManager.registerWeekdaySchedulesIfNeeded()
                await notificationManager.scheduleMorningCheckInRemindersIfNeeded()
                if !SharedFocusStore.shared.isConfirmedForToday(on: now)
                    && scheduleManager.isWeekday(now) {
                    showMorningPicker = true
                }
            }
        }
        .onReceive(clockTimer) { tick in
            now = tick
            scheduleManager.syncCurrentState(at: tick)
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusGuardOpenMorningCheckIn)) { _ in
            if scheduleManager.authorizationStatus == .approved {
                showMorningPicker = true
            }
        }
        .sheet(isPresented: $showMorningPicker) {
            morningCheckInSheet
        }
        .sheet(isPresented: $showWhitelistLinker) {
            whitelistLinkerSheet
        }
    }

    // MARK: - 1. Pantalla de Permisos Iniciales

    private var authorizationOnboardingView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            VStack(spacing: 8) {
                Text("Activa el control de Tiempo en Pantalla")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text("FocusGuard necesita permiso individual de Family Controls y notificaciones locales para bloquear tus distracciones de lunes a viernes y recordarte cada mañana.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            if let error = scheduleManager.lastErrorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(12)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }

            Button {
                Task {
                    await scheduleManager.requestSystemAuthorization()
                    await notificationManager.requestAuthorization()
                    if scheduleManager.authorizationStatus == .approved {
                        scheduleManager.registerWeekdaySchedulesIfNeeded()
                        await notificationManager.scheduleMorningCheckInRemindersIfNeeded()
                        showMorningPicker = true
                    }
                }
            } label: {
                Text("Autorizar Screen Time y Notificaciones")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)

            Spacer()
        }
        .padding()
    }

    // MARK: - 2. Dashboard Principal

    private var mainDashboardView: some View {
        let status = scheduleManager.evaluateStatus(at: now)
        let effectiveCount = SharedFocusStore.shared.filteredApplicationTokens(from: dailySelection).count

        return ScrollView {
            VStack(spacing: 20) {
                statusCard(for: status, activeBlockedCount: effectiveCount)

                if let warning = whitelistWarningMessage {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.shield.fill")
                            .foregroundStyle(.green)
                        Text(warning)
                            .font(.footnote)
                            .foregroundStyle(.primary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                }

                morningActionSection(status: status, selectedCount: effectiveCount)
                scheduleTimelineSection(currentStatus: status)
                protectedWhitelistSection
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
    }

    private func statusCard(for status: FocusScheduleStatus, activeBlockedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(status.badgeTitle, systemImage: status.symbolName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(status.accentColor)

                Spacer()

                Text(status.dayLabel)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(status.headline)
                    .font(.title2.bold())
                Text(status.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Próximo cambio de horario")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(status.nextTransitionTitle)
                        .font(.subheadline.weight(.medium))
                }

                Spacer()

                Text(status.formattedCountdown)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(status.accentColor)
            }

            if status.isActivelyBlocked {
                Text("\(activeBlockedCount) aplicaciones bloqueadas ahora (excluyendo lista blanca)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func morningActionSection(status: FocusScheduleStatus, selectedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Check-in de la mañana")
                        .font(.headline)
                    Text(
                        SharedFocusStore.shared.isConfirmedForToday(on: now)
                        ? "Confirmado hoy · \(selectedCount) apps listas para los bloques"
                        : "Sin confirmar hoy · No se aplicará bloqueo hasta confirmar"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Button {
                showMorningPicker = true
            } label: {
                Label(
                    SharedFocusStore.shared.isConfirmedForToday(on: now)
                    ? "Modificar selección de hoy"
                    : "Confirmar apps a bloquear hoy",
                    systemImage: "apps.iphone"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(SharedFocusStore.shared.isConfirmedForToday(on: now) ? .secondary : .accentColor)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func scheduleTimelineSection(currentStatus: FocusScheduleStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Horario estricto diario")
                    .font(.headline)
                Spacer()
                Text("Lun – Vie")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            scheduleRow(title: "Bloqueo 1", time: "08:00 AM – 10:50 AM", isBlocked: true, isCurrent: currentStatus.phase == .block1)
            scheduleRow(title: "Ventana libre", time: "10:50 AM – 11:20 AM", isBlocked: false, isCurrent: currentStatus.phase == .breakWindow)
            scheduleRow(title: "Bloqueo 2", time: "11:20 AM – 01:25 PM", isBlocked: true, isCurrent: currentStatus.phase == .block2)
            scheduleRow(title: "Horario libre", time: "01:25 PM – 08:00 AM", isBlocked: false, isCurrent: currentStatus.phase == .freeAfterHours)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func scheduleRow(title: String, time: String, isBlocked: Bool, isCurrent: Bool) -> some View {
        HStack {
            Image(systemName: isBlocked ? "lock.fill" : "lock.open.fill")
                .font(.subheadline)
                .foregroundStyle(isBlocked ? .red : .green)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(isCurrent ? .bold : .medium))
                Text(time)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(isCurrent ? "En curso" : (isBlocked ? "Bloqueo activo" : "Desbloqueo total"))
                .font(.caption.weight(.medium))
                .foregroundStyle(isCurrent ? .primary : .secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - 3. Lista Blanca Obligatoria (4 Apps Protegidas)

    private var protectedWhitelistSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                Text("Apps protegidas (siempre disponibles)")
                    .font(.headline)
            }

            Text("Estas 4 aplicaciones están excluidas permanentemente de ManagedSettingsStore y nunca serán bloqueadas, incluso si las seleccionas por error en el selector.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(ProtectedAppRule.allCases) { app in
                HStack {
                    Image(systemName: app.systemSymbol)
                        .foregroundStyle(.green)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(app.displayName)
                            .font(.subheadline.weight(.medium))
                        Text(app.bundleIdentifier)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Protegida")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
                .padding(.vertical, 2)
            }

            Divider()

            Button {
                showWhitelistLinker = true
            } label: {
                HStack {
                    Image(systemName: "link.badge.plus")
                    Text(
                        whitelistSelection.applicationTokens.isEmpty
                        ? "Vincular tokens locales de estas 4 apps"
                        : "Tokens protegidos vinculados (\(whitelistSelection.applicationTokens.count))"
                    )
                    .font(.caption.weight(.semibold))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 4. Modal Nativo FamilyActivityPicker (Check-in Matutino)

    private var morningCheckInSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("¿Qué aplicaciones deseas bloquear durante tus bloques de enfoque de hoy?")
                    .font(.headline)
                    .padding(.horizontal)
                    .padding(.top, 8)

                Text("Google, Google Chrome, WhatsApp y Gmail se excluirán automáticamente aunque las marques.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)

                FamilyActivityPicker(selection: $dailySelection)
                    .ignoresSafeArea(.keyboard)
            }
            .navigationTitle("Check-in matutino")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        showMorningPicker = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirmar hoy") {
                        confirmDailySelection()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var whitelistLinkerSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Selecciona Google, Google Chrome, WhatsApp y Gmail para registrar sus ApplicationToken locales en la lista blanca permanente.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.top, 8)

                FamilyActivityPicker(selection: $whitelistSelection)
            }
            .navigationTitle("Vincular lista blanca")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { showWhitelistLinker = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        SharedFocusStore.shared.saveProtectedWhitelistSelection(whitelistSelection)
                        scheduleManager.syncCurrentState(at: Date())
                        showWhitelistLinker = false
                    }
                }
            }
        }
    }

    private func confirmDailySelection() {
        let protectedTokens = SharedFocusStore.shared.loadProtectedWhitelistSelection().applicationTokens
        let removedCount = dailySelection.applicationTokens.intersection(protectedTokens).count

        // Filtra explícitamente los tokens protegidos antes de guardar en App Group
        let sanitizedSelection = SharedFocusStore.shared.sanitizedSelection(from: dailySelection)
        dailySelection = sanitizedSelection

        SharedFocusStore.shared.saveDailySelection(sanitizedSelection)
        SharedFocusStore.shared.markConfirmedForToday(date: Date())

        // Cancela avisos pendientes de 06:00-07:45 AM de hoy y sincroniza bloqueo inmediato si estamos en horario activo
        Task {
            await notificationManager.cancelPendingMorningCheckInRemindersForToday()
        }
        scheduleManager.registerWeekdaySchedulesIfNeeded()
        scheduleManager.syncCurrentState(at: Date())

        if removedCount > 0 {
            whitelistWarningMessage = "Se excluyeron \(removedCount) app(s) de la lista blanca permanente (Google, Chrome, WhatsApp o Gmail)."
        } else {
            whitelistWarningMessage = nil
        }

        showMorningPicker = false
    }
}
