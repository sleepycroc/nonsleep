import NonSleepCore
import SwiftUI

struct SafetySettingsView: View {
    static let batteryFloorRange = 5...50

    @EnvironmentObject private var engine: AppEngine
    @State private var isInstallingHelper = false

    var body: some View {
        Form {
            Section {
                Stepper(value: batteryFloor, in: Self.batteryFloorRange, step: 5) {
                    LabeledContent("배터리 하한", value: "\(engine.batteryFloorPercent)%")
                }
            } header: {
                Text("배터리")
            } footer: {
                Text("배터리로 작동 중이고 잔량이 이 값 이하가 되면 덮개 닫힘 모드를 끕니다. 화면·시스템·디스크 켜두기는 계속됩니다.")
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(KeepAwakeTarget.allCases, id: \.self) { target in
                    Toggle(target.settingsTitle, isOn: manualTargetBinding(target))
                        .disabled(engine.manualDefaultTargets == [target])
                }
            } header: {
                Text("수동 켜기 기본 대상")
            } footer: {
                Text("메뉴 막대에서 바로 켤 때 이 대상을 켜둡니다. 하나 이상 골라야 합니다.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("도우미") {
                    if engine.isHelperInstalled {
                        Label("설치됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("설치 안 됨", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                if !engine.isHelperInstalled {
                    HStack(spacing: 8) {
                        Button("도우미 설치…", action: installHelper)
                            .disabled(isInstallingHelper)
                        if isInstallingHelper {
                            ProgressView().controlSize(.small)
                            Text("설치 중…").foregroundStyle(.secondary)
                        }
                    }
                }
                if case let .helperInstallFailed(reason) = engine.lastError {
                    HStack(alignment: .firstTextBaseline) {
                        Label("설치하지 못했습니다: \(reason)", systemImage: "xmark.octagon.fill")
                            .foregroundStyle(.red)
                        Spacer()
                        Button("닫기") { engine.dismissError() }
                    }
                }
            } header: {
                Text("덮개 닫힘 모드")
            } footer: {
                Text("덮개를 닫아도 깨어 있게 하려면 관리자 암호로 도우미를 한 번 설치해야 합니다.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var batteryFloor: Binding<Int> {
        Binding(get: { engine.batteryFloorPercent }, set: { engine.setBatteryFloor(percent: $0) })
    }

    private func manualTargetBinding(_ target: KeepAwakeTarget) -> Binding<Bool> {
        Binding(
            get: { engine.manualDefaultTargets.contains(target) },
            set: { isOn in
                var targets = engine.manualDefaultTargets
                if isOn { targets.insert(target) } else { targets.remove(target) }
                engine.setManualDefaultTargets(targets)
            }
        )
    }

    private func installHelper() {
        isInstallingHelper = true
        Task {
            await engine.installLidHelper()
            isInstallingHelper = false
        }
    }
}
