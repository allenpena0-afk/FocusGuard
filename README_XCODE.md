# FocusGuard — Estructura del Proyecto en Xcode (iOS 17+ / Swift 6)

## 1. Jerarquía de Carpetas y Targets en Xcode

FocusGuard.xcodeproj
├── FocusGuard (Target: App iOS — Deployment Target: iOS 17.0, Swift 6)
│   ├── FocusGuardApp.swift
│   ├── ContentView.swift
│   ├── ScheduleManager.swift
│   ├── NotificationManager.swift
│   ├── Info.plist
│   └── FocusGuard.entitlements
│
├── Shared (Target Membership: FocusGuard + MonitorExtension + ShieldExtension + ShieldAction)
│   └── SharedFocusStore.swift
│
├── FocusGuardMonitorExtension (Target: Device Activity Monitor Extension)
│   ├── DeviceActivityMonitorExtension.swift
│   ├── Info.plist
│   └── FocusGuardMonitorExtension.entitlements
│
├── FocusGuardShieldExtension (Target: Shield Configuration Extension)
│   ├── ShieldConfigurationExtension.swift
│   ├── Info.plist
│   └── FocusGuardShieldExtension.entitlements
│
└── FocusGuardShieldAction (Target: Shield Action Extension)
    ├── ShieldActionExtension.swift
    ├── Info.plist
    └── FocusGuardShieldAction.entitlements

## 2. Capabilities Obligatorias por Target

Activa en Signing & Capabilities para TODOS los targets (App + 3 Extensiones):
1. Family Controls
   - Para pruebas en tu iPhone personal con Xcode (Development), funciona directamente con cuenta Apple Developer gratuita/pagada.
   - Para distribuir en App Store / TestFlight, solicita aprobación de Family Controls a Apple en developer.apple.com.
2. App Groups
   - Identificador idéntico en todos los targets: `group.com.focusguard.app`
   - Permite que la app principal guarde `FamilyActivitySelection`, `protectedSelection` y `confirmedDateKey` para que las extensiones en segundo plano los lean incluso con la app cerrada.
3. Notificaciones Locales (UNUserNotificationCenter)
   - No requiere el capability Push Notifications (APNs), ya que los avisos de 06:00, 06:30, 07:00, 07:30 y 07:45 AM son notificaciones locales UNCalendarNotificationTrigger.

## 3. Configuración Swift 6 (Build Settings)

- Swift Language Version: Swift 6
- Strict Concurrency Checking: Complete
- iOS Deployment Target: 17.0 (en el proyecto y en todos los targets de extensión)

## 4. Verificación en iPhone Físico (Screen Time API no funciona en Simulador)

- FamilyActivityPicker y ManagedSettingsStore requieren un iPhone físico con iOS 17+.
- Al ejecutar por primera vez:
  1. Acepta el permiso de Screen Time (AuthorizationCenter).
  2. Acepta las notificaciones locales.
  3. Vincula una sola vez las 4 apps protegidas (Google, Chrome, WhatsApp, Gmail) si deseas bloqueo preventivo por token; además, ShieldConfigurationExtension actúa como red de seguridad automática por Bundle ID.
