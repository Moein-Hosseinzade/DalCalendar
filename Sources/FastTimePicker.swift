import SwiftUI

enum FastTimeInput {
    static func hourRows(afternoon: Bool) -> [[Int]] {
        afternoon ? [Array(12...17), Array(18...23)] : [Array(0...5), Array(6...11)]
    }

    static func normalizeDigits(_ raw: String) -> String {
        var result = ""
        for scalar in raw.unicodeScalars {
            switch scalar.value {
            case 0x30...0x39: result.unicodeScalars.append(scalar)
            case 0x06F0...0x06F9: result.unicodeScalars.append(UnicodeScalar(scalar.value - 0x06F0 + 0x30)!)
            case 0x0660...0x0669: result.unicodeScalars.append(UnicodeScalar(scalar.value - 0x0660 + 0x30)!)
            default: break
            }
        }
        return result
    }

    static func parseHour(_ raw: String) -> Int? {
        let cleaned = normalizeDigits(raw)
        guard !cleaned.isEmpty, let value = Int(cleaned) else { return nil }
        return min(max(value, 0), 23)
    }

    static func parseMinute(_ raw: String) -> Int? {
        let cleaned = normalizeDigits(raw)
        guard !cleaned.isEmpty, let value = Int(cleaned) else { return nil }
        return min(max(value, 0), 59)
    }
}

struct FastTimePicker: View {
    private enum Segment: Hashable { case hour, minute }

    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let opt: Options
    @Binding var minutes: Int
    @Binding var expanded: Bool
    var showTitle: Bool = true
    var compactPill: Color? = nil
    var fillWidth: Bool = false

    @State private var editing: Segment? = nil
    @State private var draft: String = ""
    @FocusState private var focused: Segment?

    private var hour: Int { minutes / 60 }
    private var minute: Int { minutes % 60 }
    private var displayHour: Int { hour % 12 == 0 ? 12 : hour % 12 }
    private var compactLabel: String {
        number(hour,padded:true) + ":" + number(minute,padded:true)
    }

    var body: some View {
        if let pill = compactPill {
            HStack(spacing:6) {
                HStack(spacing:1) {
                    compactSegment(.hour,value:hour)
                    Text(":")
                        .font(vaz(12,bold:true))
                        .foregroundStyle(Color.accentColor)
                    compactSegment(.minute,value:minute)
                }
                .environment(\.layoutDirection,.leftToRight)

                Button {
                    commitAndEndEditing()
                    expanded.toggle()
                } label: {
                    Image(systemName:expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size:10,weight:.bold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width:16,height:18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(opt.t("باز کردن انتخابگر ساعت","Open time picker"))
                .accessibilityValue(compactLabel)
            }
            .frame(maxWidth:fillWidth ? .infinity : nil)
            .padding(.horizontal,fillWidth ? 10 : 8).padding(.vertical,5)
            .background(pill,in:RoundedRectangle(cornerRadius:8))
            .accessibilityElement(children:.contain)
            .accessibilityLabel(title)
            .accessibilityValue(compactLabel)
            .background {
                PickerPopover(isPresented:$expanded,placement:.below) { compactTimeChoices }
            }
            .onChange(of:focused) { oldFocus,newFocus in
                if newFocus == nil, let active = editing, active == oldFocus {
                    commitDraft(for:active)
                    editing = nil
                    draft = ""
                }
            }
            .onChange(of:expanded) { _,isOpen in
                if isOpen { commitAndEndEditing() }
            }
        } else {
            HStack(spacing:8) {
                if showTitle {
                    Text(title)
                    Spacer(minLength:8)
                }
                HStack(spacing:6) {
                    Button { expanded.toggle() } label: {
                        HStack(spacing:7) {
                            Image(systemName:"clock").foregroundStyle(.secondary)
                            Text(number(displayHour) + ":" + number(minute,padded:true))
                                .monospacedDigit()
                            Image(systemName:expanded ? "chevron.up" : "chevron.down")
                                .font(.system(size:9,weight:.semibold)).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel(title)
                    .accessibilityValue(number(displayHour) + ":" + number(minute,padded:true) + (hour < 12 ? " AM" : " PM"))
                    .background {
                        PickerPopover(isPresented:$expanded,placement:.below) { timeChoices }
                    }
                    HStack(spacing:2) {
                        periodButton("AM",afternoon:false)
                        periodButton("PM",afternoon:true)
                    }
                    .padding(2)
                    .background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:7))
                }
                .environment(\.layoutDirection,.leftToRight)
            }
        }
    }

    private var cellPillBg: Color {
        colorScheme == .dark ? Color(red:0.169,green:0.184,blue:0.231) : Color(red:0.945,green:0.961,blue:0.976)
    }

    @ViewBuilder
    private func compactSegment(_ segment: Segment, value: Int) -> some View {
        let formatted = number(value,padded:true)
        if editing == segment {
            ZStack {
                if draft.isEmpty {
                    Text(formatted)
                        .font(vaz(12,bold:true))
                        .monospacedDigit()
                        .foregroundStyle(Color.accentColor.opacity(0.45))
                }
                TextField("",text:$draft)
                    .textFieldStyle(.plain)
                    .font(vaz(12,bold:true))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.accentColor)
                    .focused($focused,equals:segment)
                    .onChange(of:draft) { _,newValue in
                        handleDraftChange(newValue,for:segment)
                    }
                    .onSubmit {
                        commitDraft(for:segment)
                        if segment == .hour {
                            beginEditing(.minute,commitPrevious:false)
                        } else {
                            editing = nil
                            draft = ""
                            focused = nil
                        }
                    }
                    .onKeyPress(.escape) {
                        editing = nil
                        draft = ""
                        focused = nil
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        step(segment,by:1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        step(segment,by:-1)
                        return .handled
                    }
            }
            .frame(width:22,height:18)
            .background(Color.accentColor.opacity(0.16),in:RoundedRectangle(cornerRadius:4))
        } else {
            Button {
                beginEditing(segment,commitPrevious:true)
            } label: {
                Text(formatted)
                    .font(vaz(12,bold:true))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(Color.accentColor)
                    .frame(width:22,height:18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(segment == .hour ? opt.t("ساعت","Hour") : opt.t("دقیقه","Minute"))
            .accessibilityValue(formatted)
        }
    }

    private func beginEditing(_ segment: Segment, commitPrevious: Bool) {
        if commitPrevious, let active = editing {
            commitDraft(for:active)
        }
        expanded = false
        draft = ""
        editing = segment
        DispatchQueue.main.async { focused = segment }
    }

    private func handleDraftChange(_ raw: String, for segment: Segment) {
        if segment == .hour, let colon = raw.firstIndex(where:{ $0 == ":" || $0 == "：" }) {
            let before = String(raw[..<colon])
            let after = String(raw[raw.index(after:colon)...])
            if let parsed = FastTimeInput.parseHour(before) {
                minutes = parsed * 60 + minute
            }
            let remainingDigits = String(FastTimeInput.normalizeDigits(after).prefix(2))
            draft = ""
            editing = .minute
            DispatchQueue.main.async {
                focused = .minute
                if !remainingDigits.isEmpty {
                    draft = opt.fa ? remainingDigits.map { digits(Int(String($0)) ?? 0) }.joined() : remainingDigits
                }
            }
            return
        }
        let normalized = String(FastTimeInput.normalizeDigits(raw).prefix(2))
        let display = opt.fa ? normalized.map { digits(Int(String($0)) ?? 0) }.joined() : normalized
        if display != raw {
            draft = display
            return
        }
        guard normalized.count == 2 else { return }
        if segment == .hour {
            if let parsed = FastTimeInput.parseHour(normalized) {
                minutes = parsed * 60 + minute
            }
            beginEditing(.minute,commitPrevious:false)
        } else {
            if let parsed = FastTimeInput.parseMinute(normalized) {
                minutes = hour * 60 + parsed
            }
            editing = nil
            draft = ""
            focused = nil
        }
    }

    private func commitDraft(for segment: Segment) {
        guard !draft.isEmpty else { return }
        if segment == .hour {
            if let parsed = FastTimeInput.parseHour(draft) {
                minutes = parsed * 60 + minute
            }
        } else {
            if let parsed = FastTimeInput.parseMinute(draft) {
                minutes = hour * 60 + parsed
            }
        }
    }

    private func commitAndEndEditing() {
        if let active = editing {
            commitDraft(for:active)
        }
        editing = nil
        draft = ""
        focused = nil
    }

    private func step(_ segment: Segment, by delta: Int) {
        draft = ""
        if segment == .hour {
            let next = (hour + delta + 24) % 24
            minutes = next * 60 + minute
        } else {
            let next = (minute + delta + 60) % 60
            minutes = hour * 60 + next
        }
    }

    private var compactTimeChoices: some View {
        let rows = FastTimeInput.hourRows(afternoon:hour >= 12)
        return VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(opt.t("ساعت","Hour")).font(vaz(11,bold:true)).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing:2) {
                    compactPeriodButton(opt.t("ق.ظ","AM"),afternoon:false)
                    compactPeriodButton(opt.t("ب.ظ","PM"),afternoon:true)
                }
                .padding(2)
                .background(cellPillBg,in:RoundedRectangle(cornerRadius:8))
            }
            VStack(spacing:4) {
                ForEach(rows.indices,id:\.self) { rowIndex in
                    HStack(spacing:4) {
                        ForEach(rows[rowIndex],id:\.self) { value in
                            compactCell(number(value),selected:hour == value) {
                                minutes = value * 60 + minute
                            }
                        }
                    }
                }
            }
            Text(opt.t("دقیقه","Minute")).font(vaz(11,bold:true)).foregroundStyle(.secondary)
            VStack(spacing:4) {
                HStack(spacing:4) {
                    ForEach([0,5,10,15,20,25],id:\.self) { value in
                        compactCell(number(value,padded:true),selected:minute == value) {
                            minutes = hour * 60 + value
                            expanded = false
                        }
                    }
                }
                HStack(spacing:4) {
                    ForEach([30,35,40,45,50,55],id:\.self) { value in
                        compactCell(number(value,padded:true),selected:minute == value) {
                            minutes = hour * 60 + value
                            expanded = false
                        }
                    }
                }
            }
        }
        .frame(width:244)
        .padding(12)
        .environment(\.layoutDirection,opt.fa ? .rightToLeft : .leftToRight)
    }

    private func compactPeriodButton(_ label: String, afternoon: Bool) -> some View {
        let selected = (hour >= 12) == afternoon
        return Button {
            minutes = (hour % 12 + (afternoon ? 12 : 0)) * 60 + minute
        } label: {
            Text(label)
                .font(vaz(11,bold:selected))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .padding(.horizontal,8).padding(.vertical,3)
                .background(selected ? Color.accentColor : .clear,in:RoundedRectangle(cornerRadius:5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func compactCell(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Text(label)
                .font(vaz(12,bold:selected)).monospacedDigit()
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(maxWidth:.infinity,minHeight:28)
                .background(selected ? Color.accentColor : cellPillBg,in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var timeChoices: some View {
        let hours = hour < 12 ? Array(0...11) : Array(12...23)
        return VStack(spacing:9) {
            choices(opt.t("ساعت","Hours"),values:hours,selected:hour) { value in
                minutes = value * 60 + minute
            }
            Divider()
            choices(opt.t("دقیقه","Minutes"),values:Array(stride(from:0,to:60,by:5)),selected:minute) { value in
                minutes = hour * 60 + value
            }
        }
        .frame(width:320)
        .padding(12)
        .environment(\.layoutDirection,opt.fa ? .rightToLeft : .leftToRight)
    }

    private func choices(_ label: String, values: [Int], selected: Int, choose: @escaping (Int) -> Void) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(vaz(11,bold:true)).foregroundStyle(.secondary)
            HStack(spacing:2) {
                ForEach(values,id:\.self) { value in
                    choice(number(value),selected:value == selected) { choose(value) }
                        .accessibilityLabel(label + " " + number(value))
                }
            }
            .environment(\.layoutDirection,.leftToRight)
        }
    }

    private func periodButton(_ label: String, afternoon: Bool) -> some View {
        choice(label,selected:(hour >= 12) == afternoon,expands:false) {
            minutes = (hour % 12 + (afternoon ? 12 : 0)) * 60 + minute
        }
        .accessibilityLabel(afternoon ? opt.t("بعد از ظهر","PM") : opt.t("قبل از ظهر","AM"))
    }

    private func choice(_ label: String, selected: Bool, expands: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Text(label)
                .font(vaz(11,bold:selected))
                .monospacedDigit()
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .frame(minWidth:expands ? nil : 30,maxWidth:expands ? .infinity : nil,minHeight:26)
                .background(selected ? Color.accentColor.opacity(0.16) : .clear,in:RoundedRectangle(cornerRadius:5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func number(_ value: Int, padded: Bool = false) -> String {
        let numeral = opt.fa ? digits(value) : String(value)
        guard padded && value < 10 else { return numeral }
        return (opt.fa ? "۰" : "0") + numeral
    }
}
