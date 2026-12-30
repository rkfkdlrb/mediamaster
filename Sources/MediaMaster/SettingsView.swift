import SwiftUI
import MediaCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ConvertSettings()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("변환 규격")
                .font(.title3.weight(.semibold))
            Text("이미지는 원래 비율을 유지한 채 아래 크기 안에 들어가게 줄이고, 이미 작은 파일은 그대로 둬요.")
                .font(.caption)
                .foregroundColor(.secondary)
            Form {
                Section("저장 방식") {
                    Toggle("넣은 파일을 바로 줄이기", isOn: $draft.replaceOriginals)
                    Text(draft.replaceOriginals
                         ? "바뀌기 전 원본은 휴지통으로 가요. 확인한 뒤 휴지통을 비우면 공간이 생겨요."
                         : "원본은 그대로 두고, 옆에 ‘_compact’ 폴더로 사본을 만들어요.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("이미지") {
                    numberRow("커버·박스·로고 (긴 쪽)", value: $draft.coverMax, unit: "px")
                    pairRow("스크린샷·타이틀·믹스이미지", width: $draft.screenWidth, height: $draft.screenHeight)
                    pairRow("배경 (fanart)", width: $draft.backgroundWidth, height: $draft.backgroundHeight)
                    numberRow("JPG 화질 (2 최고 ~ 31 최저)", value: $draft.jpegQuality, unit: "")
                }
                Section("동영상") {
                    numberRow("짧은 쪽 최대 (360 = 360p)", value: $draft.videoShortSide, unit: "px")
                    numberRow("최대 프레임", value: $draft.videoFPS, unit: "fps")
                    numberRow("화질 CRF (낮을수록 고화질)", value: $draft.videoCRF, unit: "")
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("기본값으로") {
                    draft = ConvertSettings()
                }
                Spacer()
                Button("취소") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("저장") {
                    model.settings = draft.sanitized
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500, height: 620)
        .onAppear {
            draft = model.settings
        }
    }

    private func numberRow(_ title: String, value: Binding<Int>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("", value: value, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
            Text(unit)
                .foregroundColor(.secondary)
                .frame(width: 28, alignment: .leading)
        }
    }

    private func pairRow(_ title: String, width: Binding<Int>, height: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("", value: width, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 60)
            Text("×")
                .foregroundColor(.secondary)
            TextField("", value: height, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 60)
            Text("px")
                .foregroundColor(.secondary)
                .frame(width: 28, alignment: .leading)
        }
    }
}
