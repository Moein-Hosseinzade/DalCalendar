import SwiftUI

struct FastTimePicker: View {
    let title: String
    let opt: Options
    @Binding var minutes: Int
    @Binding var expanded: Bool

    private var hour: Int { minutes / 60 }
    private var minute: Int { minutes % 60 }
    private var displayHour: Int { hour % 12 == 0 ? 12 : hour % 12 }

    var body: some View {
        HStack(spacing:8) {
            Text(title)
            Spacer(minLength:8)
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

    private var timeChoices: some View {
        VStack(spacing:9) {
            choices(opt.t("ساعت","Hours"),values:Array(1...12),selected:displayHour) { value in
                minutes = ((value % 12) + (hour < 12 ? 0 : 12)) * 60 + minute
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
