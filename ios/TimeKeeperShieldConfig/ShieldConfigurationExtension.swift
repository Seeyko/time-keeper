import ManagedSettings
import ManagedSettingsUI
import UIKit

final class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    private let night = UIColor(red: 0.020, green: 0.027, blue: 0.051, alpha: 1)
    private let lume = UIColor(red: 0.651, green: 0.949, blue: 0.784, alpha: 1)

    private func make(title: String) -> ShieldConfiguration {
        ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: night,
            icon: UIImage(named: "owl-cadenas"),
            title: ShieldConfiguration.Label(text: title, color: UIColor(red: 0.925, green: 0.898, blue: 0.831, alpha: 1)),
            subtitle: ShieldConfiguration.Label(
                text: "À demain.",
                color: UIColor(red: 0.557, green: 0.580, blue: 0.651, alpha: 1)
            ),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Fermer", color: night),
            primaryButtonBackgroundColor: lume,
            secondaryButtonLabel: nil
        )
    }

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(title: "\(application.localizedDisplayName ?? "Cette app") est bloquée")
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(title: "\(application.localizedDisplayName ?? "Cette app") est bloquée")
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(title: "\(webDomain.domain ?? "Ce site") est bloqué")
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(title: "\(webDomain.domain ?? "Ce site") est bloqué")
    }
}
