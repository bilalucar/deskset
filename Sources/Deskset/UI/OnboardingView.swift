import DesksetCore
import SwiftUI

/// First-run guide: welcome, Accessibility permission, Mission Control
/// settings and saving a first layout. Satisfied steps are skipped.
struct OnboardingView: View {
    let onFinish: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var flow = OnboardingFlow()
    @State private var layoutName = ""

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch flow.step {
                case .welcome: welcome
                case .accessibility: accessibility
                case .missionControl: missionControl
                case .firstLayout: firstLayout
                case .done: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 48)
            .padding(.top, 40)
            .animation(.easeInOut(duration: 0.2), value: flow.step)

            Divider()
            footer
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
        .frame(width: 620, height: 520)
        .onAppear {
            model.refreshEnvironment()
            layoutName = model.store.uniqueName(startingWith: L("new.defaultName"))
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshEnvironment()
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
            Text(L("onboarding.welcomeTitle", AppInfo.name))
                .font(.largeTitle.weight(.semibold))
            Text(L("onboarding.welcomeMessage"))
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                feature("rectangle.3.group", L("onboarding.feature1"))
                feature("keyboard", L("onboarding.feature2"))
                feature("lock", L("onboarding.feature3"))
            }
            .padding(.top, 6)
        }
    }

    private var accessibility: some View {
        stepLayout(
            icon: "lock.shield",
            title: L("onboarding.accessibilityTitle"),
            message: L("onboarding.accessibilityMessage", AppInfo.name)
        ) {
            RequirementRow(
                title: L("requirement.accessibility"),
                detail: model.isTrusted
                    ? L("onboarding.accessibilityGranted")
                    : L("onboarding.accessibilityHint", AppInfo.name),
                isMet: model.isTrusted,
                actionTitle: L("permission.grant"),
                action: model.requestAccessibility
            )
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
        }
    }

    private var missionControl: some View {
        stepLayout(
            icon: "square.grid.3x1.below.line.grid.1x2",
            title: L("onboarding.missionControlTitle"),
            message: L("onboarding.missionControlMessage")
        ) {
            VStack(spacing: 10) {
                RequirementRow(
                    title: L("requirement.separateSpaces"),
                    detail: L("requirement.separateSpacesDetail"),
                    isMet: !model.unmetRequirements.contains(.separateSpacesPerDisplay),
                    actionTitle: L("requirement.openSettings"),
                    action: SystemSettings.openDesktopAndDock
                )
                Divider()
                RequirementRow(
                    title: L("requirement.fixedOrder"),
                    detail: L("requirement.fixedOrderDetail"),
                    isMet: !model.unmetRequirements.contains(.fixedSpaceOrder),
                    actionTitle: L("requirement.openSettings"),
                    action: SystemSettings.openDesktopAndDock
                )
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
            Button(L("requirement.recheck")) { model.refreshEnvironment() }
                .controlSize(.small)
        }
    }

    private var firstLayout: some View {
        stepLayout(
            icon: "plus.rectangle.on.rectangle",
            title: L("onboarding.firstLayoutTitle"),
            message: L("onboarding.firstLayoutMessage")
        ) {
            HStack {
                TextField(L("new.namePlaceholder"), text: $layoutName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(saveFirstLayout)
                Button(L("onboarding.saveNow"), action: saveFirstLayout)
                    .buttonStyle(.borderedProminent)
                    .disabled(layoutName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let banner = model.banner, banner.kind == .error {
                Text(banner.message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var done: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 60))
                .foregroundStyle(.green)
            Text(L("onboarding.doneTitle"))
                .font(.largeTitle.weight(.semibold))
            Text(L("onboarding.doneMessage"))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            Image(systemName: "rectangle.3.group")
                .font(.system(size: 28))
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary))
        }
    }

    // MARK: Building blocks

    private var footer: some View {
        HStack {
            if flow.step != .welcome && flow.step != .done {
                Button(L("onboarding.back")) {
                    model.refreshEnvironment()
                    flow.goBack(
                        isTrusted: model.isTrusted,
                        unmetRequirements: model.unmetRequirements,
                        hasLayouts: !model.layouts.isEmpty
                    )
                }
            }
            Spacer()
            stepDots
            Spacer()
            switch flow.step {
            case .done:
                Button(L("onboarding.finish"), action: finish)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .accessibility where !model.isTrusted,
                 .missionControl where !model.unmetRequirements.isEmpty,
                 .firstLayout:
                Button(L("onboarding.skip"), action: advance)
            default:
                Button(L("onboarding.continue"), action: advance)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var stepDots: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.self) { step in
                Circle()
                    .fill(step == flow.step ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            }
        }
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .frame(width: 22)
                .foregroundStyle(Color.accentColor)
            Text(text)
        }
    }

    private func stepLayout<Content: View>(
        icon: String,
        title: String,
        message: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.title.weight(.semibold))
            Text(message)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            content()
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func advance() {
        model.refreshEnvironment()
        flow.advance(
            isTrusted: model.isTrusted,
            unmetRequirements: model.unmetRequirements,
            hasLayouts: !model.layouts.isEmpty
        )
    }

    private func saveFirstLayout() {
        if model.saveNewLayout(name: layoutName) {
            advance()
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: AppDelegate.didCompleteOnboardingKey)
        onFinish()
    }
}
