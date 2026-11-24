# Compilar FocusGuard (.ipa) desde Windows usando la nube

Como estás en **Windows**, no puedes ejecutar Xcode directamente en tu PC, pero sí puedes preparar el repositorio en GitHub y compilar el `.ipa` en una máquina macOS en la nube (**Codemagic** o **GitHub Actions**).

## 1. Qué ya viene separado en este paquete
- `FocusGuard/` — App principal SwiftUI (`FocusGuardApp.swift`, `ContentView.swift`, `ScheduleManager.swift`, `NotificationManager.swift`, `Info.plist`, `FocusGuard.entitlements`).
- `Shared/` — `SharedFocusStore.swift` (compartido entre la app y las 3 extensiones).
- `FocusGuardMonitorExtension/` — `DeviceActivityMonitorExtension.swift`, `Info.plist`, `FocusGuardMonitorExtension.entitlements`.
- `FocusGuardShieldExtension/` — `ShieldConfigurationExtension.swift`, `Info.plist`, `FocusGuardShieldExtension.entitlements`.
- `FocusGuardShieldAction/` — `ShieldActionExtension.swift` (separado para el target Shield Action), `Info.plist`, `FocusGuardShieldAction.entitlements`.

## 2. Importante antes de generar el .ipa
1. **Proyecto Xcode (`.xcodeproj`):** Este paquete contiene el código fuente y configuraciones organizadas por target, pero **no trae aún un `.xcodeproj` compilable** ni certificados/perfiles de firma de Apple. En macOS (o en un paso de automatización como `xcodegen` / script en Xcode), se debe crear o generar `FocusGuard.xcodeproj` vinculando cada target a su carpeta y `.entitlements` / `Info.plist`.
2. **Bundle IDs y App Group:**
   - Asigna un Bundle ID único a la app principal (ej. `com.tuusuario.focusguard`) y a cada extensión (ej. `com.tuusuario.focusguard.monitor`, `com.tuusuario.focusguard.shield`, `com.tuusuario.focusguard.shieldaction`).
   - Mantén el mismo App Group `group.com.focusguard.app` y `Family Controls` en los 4 targets.
3. **Dispositivo físico iOS 17+:** Las APIs `FamilyControls`, `DeviceActivity` y `ManagedSettings` requieren un **iPhone físico con iOS 17 o superior** (no funcionan en el simulador).
