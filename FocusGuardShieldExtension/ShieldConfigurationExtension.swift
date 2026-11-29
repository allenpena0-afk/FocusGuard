import Foundation
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Red de seguridad obligatoria: dentro de ShieldConfigurationDataSource es el único lugar
/// donde Apple permite leer `application.bundleIdentifier` en tiempo de ejecución.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        if let bundleId = application.bundleIdentifier,
           ProtectedAppRule.isProtected(bundleIdentifier: bundleId) {
            return ShieldConfiguration(
                backgroundBlurStyle: .systemMaterial,
                backgroundColor: UIColor.systemBackground,
                icon: UIImage(systemName: "checkmark.shield.fill"),
                title: ShieldConfiguration.Label(
                    text: "App protegida por FocusGuard",
                    color: UIColor.label
                ),
                subtitle: ShieldConfiguration.Label(
                    text: "Esta aplicación pertenece a tu lista blanca permanente. Toca Desbloquear para abrirla.",
                    color: UIColor.secondaryLabel
                ),
                primaryButtonLabel: ShieldConfiguration.Label(
                    text: "Desbloquear ahora",
                    color: UIColor.white
                ),
                primaryButtonBackgroundColor: UIColor.systemGreen
            )
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: UIColor.black.withAlphaComponent(0.92),
            icon: UIImage(systemName: "lock.shield.fill"),
            title: ShieldConfiguration.Label(
                text: "Enfoque activo · FocusGuard",
                color: UIColor.white
            ),
            subtitle: ShieldConfiguration.Label(
                text: "Esta app está bloqueada durante tu bloque de enfoque. Google, Chrome, WhatsApp y Gmail siguen disponibles.",
                color: UIColor.lightGray
            ),
            primaryButtonLabel: ShieldConfiguration.Label(
                text: "Entendido",
                color: UIColor.black
            ),
            primaryButtonBackgroundColor: UIColor.white
        )
    }
}
