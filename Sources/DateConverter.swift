import SwiftUI

struct DateConverter: View {
    static let width: CGFloat = 416

    @ObservedObject var opt: Options
    @Environment(\.displayScale) private var displayScale
    @FocusState private var inputFocused: Bool
    @State private var day: CivilDay
    @State private var source: Calendar.Identifier
    @State private var input: String
    @State private var copyFeedback: UUID?
    @State private var dateOpen = false
    let onSize: (CGSize, Bool) -> Void

    init(opt: Options, day: CivilDay, onSize: @escaping (CGSize, Bool) -> Void) {
        self.opt = opt
        self.onSize = onSize
        _day = State(initialValue:day)
        _source = State(initialValue:opt.primary)
        _input = State(initialValue:Self.inputText(for:day,calendar:opt.primary))
    }

    private var destination: Calendar.Identifier { source == .persian ? .gregorian : .persian }
    private var parsed: CivilDay? { CivilDay.parse(input,kind:source) }
    private var converted: String? { parsed?.label(destination) }
    private var copied: Bool { copyFeedback != nil }

    var body: some View {
        FittedWindow(width:Self.width,bodyLimit:430,inset:20,onSize:onSize) {
            EmptyView()
        } fields: {
            VStack(spacing:8) {
                sourceCard
                swapRow
                resultCard
            }
        } footer: {
            EmptyView()
        }
        .font(vaz(14))
        .environment(\.layoutDirection,opt.fa ? .rightToLeft : .leftToRight)
        .onChange(of:input) { _, value in
            copyFeedback = nil
            if let valid = CivilDay.parse(value,kind:source) { day = valid }
        }
        .task(id:copyFeedback) {
            guard let current = copyFeedback else { return }
            do { try await Task.sleep(for:.seconds(1.5)) }
            catch { return }
            if copyFeedback == current { copyFeedback = nil }
        }
    }

    private var sourceCard: some View {
        VStack(alignment:.leading,spacing:10) {
            calendarHeading(source,caption:opt.t("مبدأ","From"),icon:"calendar")
            HStack(spacing:8) {
                TextField(opt.t("سال/ماه/روز","Year/month/day"),text:$input)
                    .font(vaz(17))
                    .monospacedDigit()
                    .textFieldStyle(.plain)
                    .focused($inputFocused)
                    .environment(\.layoutDirection,.leftToRight)
                    .padding(.horizontal,10)
                    .frame(height:36)
                    .background(.background,in:RoundedRectangle(cornerRadius:9))
                    .overlay {
                        RoundedRectangle(cornerRadius:9)
                            .strokeBorder(inputFocused ? Color.accentColor : .secondary.opacity(0.24),
                                          lineWidth:inputFocused ? (1.5 * displayScale).rounded() / displayScale : 1)
                            .allowsHitTesting(false)
                    }
                DatePickerButton(kind:source,selection:day,label:opt.t("انتخاب تاریخ","Pick date"),
                                 isPresented:$dateOpen) { select($0) }
                    .controlSize(.large)
                    .fixedSize()
            }
        }
        .padding(14)
        .background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:15))
    }

    private var swapRow: some View {
        HStack(spacing:10) {
            Rectangle().fill(Color(nsColor:.separatorColor)).frame(height:1 / displayScale)
            Button(action:swap) {
                Image(systemName:"arrow.up.arrow.down")
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width:32,height:28)
                    .background(Color.accentColor.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(opt.t("جابه‌جایی تقویم‌ها","Swap calendars"))
            .help(opt.t("جابه‌جایی تقویم‌ها","Swap calendars"))
            Rectangle().fill(Color(nsColor:.separatorColor)).frame(height:1 / displayScale)
        }
        .padding(.horizontal,14)
    }

    private var resultCard: some View {
        VStack(alignment:.leading,spacing:8) {
            calendarHeading(destination,caption:opt.t("مقصد","To"),icon:"calendar.badge.checkmark")
            HStack(spacing:12) {
                if let converted {
                    Text(converted)
                        .font(vaz(26,bold:true))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else {
                    Text(opt.t("تاریخ معتبر وارد کنید","Enter a valid date"))
                        .font(vaz(14)).foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
                copyButton
            }
            .frame(height:40)
        }
        .padding(14)
        .background(Color.accentColor.opacity(0.075),in:RoundedRectangle(cornerRadius:15))
        .overlay {
            RoundedRectangle(cornerRadius:15)
                .strokeBorder(Color.accentColor.opacity(0.15))
                .allowsHitTesting(false)
        }
    }

    private func calendarHeading(_ calendar: Calendar.Identifier, caption: String, icon: String) -> some View {
        HStack(spacing:9) {
            Image(systemName:icon)
                .font(.system(size:13,weight:.medium))
                .foregroundStyle(Color.accentColor)
                .frame(width:29,height:29)
                .background(Color.accentColor.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
                .accessibilityHidden(true)
            Text(caption).font(vaz(12)).foregroundStyle(.secondary)
            Text(calendar == .persian ? opt.t("شمسی","Persian") : opt.t("میلادی","Gregorian"))
                .font(vaz(15,bold:true))
        }
        .accessibilityElement(children:.combine)
    }

    private var copyButton: some View {
        Button(action:copy) {
            HStack(spacing:6) {
                Image(systemName:copied ? "checkmark" : "doc.on.doc")
                    .frame(width:14)
                ZStack {
                    Text(opt.t("کپی","Copy")).opacity(copied ? 0 : 1)
                    Text(opt.t("کپی شد","Copied")).opacity(copied ? 1 : 0)
                }
            }
            .font(vaz(13,bold:true))
            .padding(.horizontal,11)
            .frame(height:32)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(converted == nil)
        .opacity(converted == nil ? 0.5 : 1)
        .accessibilityLabel(copied ? opt.t("کپی شد","Copied") : opt.t("کپی تاریخ","Copy date"))
    }

    private func swap() {
        let current = parsed ?? day
        dateOpen = false
        source = destination
        select(current)
    }

    private func select(_ date: CivilDay) {
        day = date
        input = Self.inputText(for:date,calendar:source)
        copyFeedback = nil
    }

    private func copy() {
        guard let converted else { return }
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        if clipboard.setString(converted,forType:.string) {
            copyFeedback = UUID()
            AccessibilityNotification.Announcement(opt.t("کپی شد","Copied")).post()
        }
    }

    private static func inputText(for day: CivilDay, calendar: Calendar.Identifier) -> String {
        let p = day.parts(calendar)
        return [p.year!,p.month!,p.day!].map { calendar == .persian ? digits($0) : String($0) }.joined(separator:"/")
    }
}
