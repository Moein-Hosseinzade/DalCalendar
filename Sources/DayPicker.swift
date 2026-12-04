import SwiftUI

extension CivilDay {
    func label(_ kind: Calendar.Identifier) -> String {
        let p = parts(kind)
        return kind == .persian ? "\(digits(p.day!)) \(heading(self,kind))" : "\(westernMonths[month-1]) \(day), \(year)"
    }
    func shortLabel(_ kind: Calendar.Identifier) -> String {
        let p = parts(kind)
        return kind == .persian
            ? "\(digits(p.day!)) \(persianMonths[p.month!-1])"
            : "\(String(westernMonths[month-1].prefix(3))) \(day)"
    }
    static func parse(_ input: String, kind: Calendar.Identifier) -> Self? {
        let ascii = input.map { c in c.wholeNumberValue.map(String.init) ?? String(c) }.joined()
        let pieces = ascii.split(omittingEmptySubsequences:false,whereSeparator:{ "/-.".contains($0) })
        guard pieces.count == 3 else { return nil }; let fields = pieces.compactMap { Int($0) }
        guard fields.count == 3, (1...9999).contains(fields[0]), (1...12).contains(fields[1]), (1...31).contains(fields[2]) else { return nil }
        let c = DateComponents(year:fields[0],month:fields[1],day:fields[2],hour:12)
        guard let instant = calendar(kind).date(from:c) else { return nil }
        let result = CivilDay(instant), parts = result.parts(kind)
        return parts.year == c.year && parts.month == c.month && parts.day == c.day ? result : nil
    }
}

struct DatePickerButton: View {
    let kind: Calendar.Identifier
    let selection: CivilDay
    let label: String
    var earliest: CivilDay? = nil
    var pillBackground: Color? = nil
    var fillWidth: Bool = false
    @Binding var isPresented: Bool
    let choose: (CivilDay) -> Void

    var body: some View {
        Group {
            if let pillBackground {
                Button { isPresented.toggle() } label: {
                    Text(label)
                        .font(vaz(12,bold:true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(isPresented ? Color.accentColor : Color.primary)
                        .frame(maxWidth:fillWidth ? .infinity : nil)
                        .padding(.horizontal,10).padding(.vertical,6)
                        .background(pillBackground,in:RoundedRectangle(cornerRadius:8))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Button { isPresented.toggle() } label: {
                    HStack {
                        Text(label)
                        Image(systemName:"calendar")
                    }
                }
                .tint(isPresented ? .accentColor : nil)
            }
        }
        .background {
            PickerPopover(isPresented:$isPresented,placement:.left) {
                DayPicker(kind:kind,selection:selection,earliest:earliest) { day in
                    choose(day)
                    isPresented = false
                }
                .fixedSize()
            }
        }
    }
}

struct DayPicker: View {
    let kind: Calendar.Identifier
    let selection: CivilDay
    let choose: (CivilDay) -> Void
    let earliest: CivilDay?
    @State private var page: CivilDay
    init(kind: Calendar.Identifier,selection: CivilDay,earliest: CivilDay? = nil,choose: @escaping (CivilDay) -> Void) {
        self.kind = kind; self.selection = selection; self.choose = choose; self.earliest = earliest
        _page = State(initialValue:selection.monthStart(kind))
    }
    var body: some View {
        VStack(spacing:8) {
            HStack {
                arrow(1,"chevron.left")
                Spacer()
                Text(heading(page,kind)).font(vaz(16,bold:true))
                Spacer()
                arrow(-1,"chevron.right")
            }
            Grid(horizontalSpacing:2,verticalSpacing:2) {
                GridRow {
                    ForEach(0..<7,id:\.self) { i in
                        Text((kind == .persian ? ["ج","پ","چ","س","د","ی","ش"] : ["Fr","Th","We","Tu","Mo","Su","Sa"])[i])
                            .font(vaz(11,bold:true)).foregroundStyle(.secondary)
                    }
                }
                let cells = page.grid(kind)
                ForEach(0..<6,id:\.self) { row in
                    GridRow {
                        ForEach(0..<7,id:\.self) { col in
                            let index = row*7+6-col
                            if index < cells.count {
                                let day = cells[index], n = day.parts(kind).day!
                                Button { choose(day) } label:{
                                    Text(kind == .persian ? digits(n) : String(n))
                                        .font(vaz(14)).frame(width:32,height:30)
                                        .foregroundStyle(day == selection ? Color.white : Color.primary)
                                        .background(day == selection ? Color.blue : .clear,in:Circle())
                                        .opacity(day.parts(kind).month == page.parts(kind).month ? 1 : 0.42)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .disabled(earliest.map { day < $0 } ?? false)
                                    .opacity((earliest.map { day < $0 } ?? false) ? 0.35 : 1)
                                    .accessibilityLabel(day.label(kind))
                            } else {
                                Color.clear.frame(width:32,height:30).accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
        }.padding(12).environment(\.layoutDirection,.leftToRight)
    }
    func arrow(_ offset: Int,_ symbol: String) -> some View {
        Button { page = page.moveMonth(offset,kind) } label:{
            Image(systemName:symbol).frame(width:35,height:30).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
