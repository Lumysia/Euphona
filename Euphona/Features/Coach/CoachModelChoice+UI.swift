import EuphonaKit
import SwiftUI

extension CoachModelChoice {
    static var offered: [CoachModelChoice] {
        allCases.filter { $0 != .privateCloud || LanguageCoach.isAvailable(.privateCloud) }
    }

    static var recommended: CoachModelChoice { LanguageCoach.isAvailable(.onDevice) ? .onDevice : .off }

    var title: LocalizedStringResource {
        switch self {
        case .onDevice: .coachModelOnDevice
        case .privateCloud: .coachModelCloud
        case .off: .coachModelOff
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .onDevice: .coachModelOnDeviceDetail
        case .privateCloud: .coachModelCloudDetail
        case .off: .coachModelOffDetail
        }
    }
}

struct CoachModelSection: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Section {
            Picker(selection: $settings.coachModel) {
                ForEach(CoachModelChoice.offered, id: \.self) { Text($0.title).tag($0) }
            } label: { Text(.settingsCoachModel) }
        } footer: {
            if settings.coachModel != .off, !LanguageCoach.isAvailable(settings.coachModel) {
                Text(.settingsCoachModelUnavailable)
            } else {
                Text(settings.coachModel.subtitle)
            }
        }
    }
}
