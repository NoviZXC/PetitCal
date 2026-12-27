//
//  DateTimePicker.swift
//  Petit Cal
//

import SwiftUI

/// A date and, unless it's nil, a time. Each is a button that opens a
/// popover: a month to pick the day, or a list of times.
struct DateTimeField: View {
    let label: String
    let date: Date
    let calendar: Calendar
    /// Earlier days can't be picked.
    var minimum: Date?
    var times: TimeOptions?
    let onChange: (Date) -> Void

    @State private var showsDays = false
    @State private var showsTimes = false

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                ValueButton(text: date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()), isOpen: $showsDays)
                    .accessibilityLabel(label)
                    .popover(isPresented: $showsDays, arrowEdge: .bottom) {
                        DayPicker(label: label, date: date, calendar: calendar, minimum: minimum, onChange: onChange) { showsDays = false }
                    }
                if let times {
                    ValueButton(text: TimeOptions.text(date), isOpen: $showsTimes)
                        .accessibilityLabel(label)
                        .popover(isPresented: $showsTimes, arrowEdge: .bottom) {
                            TimePicker(label: label, date: date, options: times, onChange: onChange) { showsTimes = false }
                        }
                }
            }
        }
    }
}

private struct ValueButton: View {
    let text: String
    @Binding var isOpen: Bool
    @State private var isHovered = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            Text(text)
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(isOpen ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.primary.opacity(isHovered || isOpen ? 0.12 : 0.07), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .contentShape(.focusEffect, .capsule)
        // Tab stops here like it does in text fields, also when the user
        // doesn't navigate to every button with the keyboard.
        .focusable(interactions: .edit)
        .onKeyPress(.space) {
            isOpen = true
            return .handled
        }
        .onHover { isHovered = $0 }
        .accessibilityValue(text)
    }
}

// MARK: - Day

/// A month to pick a day from. The arrow keys move the day.
private struct DayPicker: View {
    let label: String
    let date: Date
    let calendar: Calendar
    let minimum: Date?
    let onChange: (Date) -> Void
    let onDone: () -> Void

    @State private var month: MoDate
    @State private var hovered: MoDate?
    @FocusState private var isFocused: Bool
    private let metrics = Preferences.shared.metrics
    private let weekStart = Preferences.shared.weekStart

    init(label: String, date: Date, calendar: Calendar, minimum: Date?, onChange: @escaping (Date) -> Void, onDone: @escaping () -> Void) {
        self.label = label
        self.date = date
        self.calendar = calendar
        self.minimum = minimum
        self.onChange = onChange
        self.onDone = onDone
        _month = State(initialValue: MakeDateWithNSDate(date, calendar).firstOfMonth)
    }

    private var selected: MoDate { MakeDateWithNSDate(date, calendar) }
    private var first: MoDate { minimum.map { MakeDateWithNSDate($0, calendar) } ?? MakeDate(Int(MIN_MODATE_YEAR), 0, 1) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                monthMenu
                Spacer(minLength: 4)
                GlyphButton("chevron.left", L("Previous Month"), "", metrics) { show(month.adding(months: -1)) }
                    .disabled(month <= first)
                GlyphButton("chevron.right", L("Next Month"), "", metrics) { show(month.adding(months: 1)) }
            }
            VStack(spacing: 0) {
                let symbols = CalendarModel.weekdaySymbols(weekStart: weekStart)
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        Text(symbols[column])
                            .font(.system(size: metrics.fontSize - 2, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: metrics.cellWidth, height: metrics.fontSize + 8)
                    }
                }
                .accessibilityHidden(true)
                let start = month.adding(days: -((month.weekday - weekStart + 7) % 7))
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in day(start.adding(days: row * 7 + column)) }
                    }
                }
            }
        }
        .padding(metrics.padding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            let days = [.leftArrow: -1, .rightArrow: 1, .upArrow: -7, .downArrow: 7][press.key] ?? 0
            let day = selected.adding(days: days)
            pick(day)
            if day >= first { AccessibilityNotification.Announcement(Self.name(of: day, calendar)).post() }
            return .handled
        }
        .onKeyPress(keys: [.return, .space, .escape]) { _ in
            onDone()
            return .handled
        }
    }

    private var monthMenu: some View {
        Menu {
            ForEach(0..<12, id: \.self) { index in
                let other = MakeDate(month.year, index, 1)
                Button(CalendarModel.title(ofMonth: other)) { show(other) }
                    .disabled(other < first.firstOfMonth)
            }
            Divider()
            ForEach([-1, 1, 2, 3, 4, 5], id: \.self) { years in
                let other = MakeDate(month.year + years, month.month, 1)
                Button(CalendarModel.title(ofMonth: other)) { show(other) }
                    .disabled(other < first.firstOfMonth)
            }
        } label: {
            Text(CalendarModel.title(ofMonth: month))
                .font(.system(size: metrics.fontSize + 1, weight: .semibold))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .padding(.leading, 6)
    }

    private func day(_ day: MoDate) -> some View {
        let isSelected = day == selected
        let isToday = day == MakeDateWithNSDate(Date(), calendar)
        let isEnabled = day >= first
        return Button {
            pick(day)
            onDone()
        } label: {
            Text("\(day.day)")
                .font(.system(size: metrics.fontSize, weight: isSelected || isToday ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(isSelected ? AnyShapeStyle(.white)
                    : !isEnabled ? AnyShapeStyle(.quaternary)
                    : isToday ? AnyShapeStyle(Color.accentColor)
                    : day.month == month.month ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: metrics.daySize + 4, height: metrics.daySize + 4)
                .background {
                    if isSelected { Circle().fill(Color.accentColor) }
                    else if day == hovered { Circle().fill(.primary.opacity(0.1)) }
                }
                .frame(width: metrics.cellWidth, height: metrics.cellHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!isEnabled)
        .onHover { isOver in
            if isOver, isEnabled { hovered = day } else if hovered == day { hovered = nil }
        }
        .accessibilityLabel(Self.name(of: day, calendar))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private static func name(of day: MoDate, _ calendar: Calendar) -> String {
        MakeNSDateWithDate(day, calendar).formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }

    private func show(_ other: MoDate) {
        guard Int(MIN_MODATE_YEAR)...Int(MAX_MODATE_YEAR) ~= other.year else { return NSSound.beep() }
        month = max(other, first.firstOfMonth).firstOfMonth
    }

    /// Change the day and keep the time.
    private func pick(_ day: MoDate) {
        guard day >= first, day.year <= Int(MAX_MODATE_YEAR) else { return NSSound.beep() }
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let start: Date = MakeNSDateWithDate(day, calendar)
        onChange(calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: start) ?? start)
        show(day)
    }
}

// MARK: - Time

/// The times a list offers, and how to read one the user types.
struct TimeOptions {
    struct Option: Identifiable {
        let date: Date
        /// How long the event would be.
        var duration: String?
        var id: Date { date }
    }

    let options: [Option]
    private let calendar: Calendar
    /// The start of the event, if these are times for its end.
    private let start: Date?

    /// Every 15 minutes of the date's day.
    init(on date: Date, calendar: Calendar) {
        self.calendar = calendar
        start = nil
        options = Self.day(of: date, calendar: calendar).map { Option(date: $0) }
    }

    /// The times for the end of an event: up to a day after it starts, with
    /// its duration. If it ends later, the times of that day.
    init(end: Date, after start: Date, calendar: Calendar) {
        self.calendar = calendar
        self.start = start
        guard end.timeIntervalSince(start) < 86400 else {
            options = Self.day(of: end, calendar: calendar).filter { $0 > start }.map { Option(date: $0) }
            return
        }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.hour, .minute]
        let minutes = Array(stride(from: 15, to: 120, by: 15)) + Array(stride(from: 120, to: 1440, by: 30))
        options = minutes.map { Option(date: start.addingTimeInterval(Double($0) * 60), duration: formatter.string(from: Double($0) * 60)) }
    }

    private static func day(of date: Date, calendar: Calendar) -> [Date] {
        var dates: [Date] = []
        for minute in stride(from: 0, to: 1440, by: 15) {
            // When the clock goes forward, some times don't exist.
            if let time = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date), time > (dates.last ?? .distantPast) {
                dates.append(time)
            }
        }
        return dates
    }

    static func text(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Read a time like 8:35, 835, 8.35 pm, 8p or 20:35.
    func read(_ text: String, current: Date) -> Date? {
        guard let time = Self.parse(text, am: calendar.amSymbol, pm: calendar.pmSymbol) else { return nil }
        let isAfternoon = calendar.component(.hour, from: current) >= 12
        let hours = time.isAmbiguous && Self.uses12Hours ? [time.hour % 12, time.hour % 12 + 12] : [time.hour]
        func dates(on day: Date) -> [Date] {
            hours.compactMap { calendar.date(bySettingHour: $0, minute: time.minute, second: 0, of: day) }
        }
        guard let start else {
            // The same half of the day as now, unless it's too early.
            return isAfternoon || hours[0] < 7 ? dates(on: current).last : dates(on: current).first
        }
        if !calendar.isDate(current, inSameDayAs: start) {
            // Keep the day and the half of the day, unless the event would
            // no longer be shorter than a day, like the ones in the list.
            let isShort = current.timeIntervalSince(start) < 86400
            let sameDay = dates(on: current).filter { $0 >= start && (!isShort || $0.timeIntervalSince(start) < 86400) }
            if let date = isAfternoon ? sameDay.last : sameDay.first { return date }
        }
        // The first one since it starts, maybe on the next day.
        let nextDay = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return (dates(on: start) + dates(on: nextDay)).first { $0 >= start }
    }

    static var uses12Hours: Bool {
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
    }

    /// `isAmbiguous` means it could be in the morning or in the afternoon.
    static func parse(_ text: String, am: String, pm: String) -> (hour: Int, minute: Int, isAmbiguous: Bool)? {
        func letters(_ text: String) -> String { text.lowercased().filter(\.isLetter) }
        var numbers: [[Int]] = []
        var isInNumber = false
        for character in text {
            if let digit = character.wholeNumberValue, digit < 10 {
                if isInNumber { numbers[numbers.count - 1].append(digit) } else { numbers.append([digit]) }
                isInNumber = true
            } else {
                isInNumber = false
            }
        }
        func value(_ digits: some Sequence<Int>) -> Int { digits.reduce(0) { $0 * 10 + $1 } }
        var hour: Int, minute = 0
        switch numbers.map(\.count) {
        case [1], [2]: hour = value(numbers[0])
        case [3], [4]: (hour, minute) = (value(numbers[0].dropLast(2)), value(numbers[0].suffix(2)))
        case [1, 2], [2, 2]: (hour, minute) = (value(numbers[0]), value(numbers[1]))
        default: return nil
        }
        guard hour < 24, minute < 60 else { return nil }
        let suffix = letters(text)
        let isPM: Bool
        switch suffix {
        case "", "h": return (hour, minute, (1...12).contains(hour) && !(numbers[0].first == 0))
        case "a", "am", letters(am): isPM = false
        case "p", "pm", letters(pm): isPM = true
        default: return nil
        }
        if hour > 12 || hour == 0 { return isPM == (hour > 12) ? (hour, minute, false) : nil }
        hour = hour % 12 + (isPM ? 12 : 0)
        return (hour, minute, false)
    }
}

/// A list of times, under a field to type another one.
private struct TimePicker: View {
    let label: String
    let date: Date
    let options: TimeOptions
    let onChange: (Date) -> Void
    let onDone: () -> Void

    @State private var text: String
    /// The time before typing. Esc goes back to it.
    @State private var original: Date
    @State private var isEdited = false
    @State private var hovered: Date?
    @FocusState private var isFocused: Bool
    private let metrics = Preferences.shared.metrics

    init(label: String, date: Date, options: TimeOptions, onChange: @escaping (Date) -> Void, onDone: @escaping () -> Void) {
        self.label = label
        self.date = date
        self.options = options
        self.onChange = onChange
        self.onDone = onDone
        _text = State(initialValue: TimeOptions.text(date))
        _original = State(initialValue: date)
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("", text: Binding(get: { text }, set: type))
                .accessibilityLabel(label)
                .textFieldStyle(.plain)
                .font(.system(size: metrics.fontSize + 1, weight: .semibold).monospacedDigit())
                .multilineTextAlignment(.center)
                .padding(.vertical, 6)
                .background(.primary.opacity(0.07), in: .capsule)
                .padding(8)
                .focused($isFocused)
                .onSubmit(submit)
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    move(down: press.key == .downArrow)
                    return .handled
                }
                .onKeyPress(.escape) {
                    if isEdited { onChange(original) }
                    onDone()
                    return .handled
                }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(options.options) { row($0).id($0.date) }
                    }
                    .padding(6)
                }
                .onAppear { proxy.scrollTo(nearest, anchor: .center) }
                .onChange(of: date) { proxy.scrollTo(nearest) }
            }
            .frame(height: 216)
        }
        .frame(width: options.options.contains { $0.duration != nil } ? 190 : 140)
        .onAppear { isFocused = true }
    }

    private var nearest: Date? {
        options.options.last { $0.date <= date }?.date ?? options.options.first?.date
    }

    private func row(_ option: TimeOptions.Option) -> some View {
        let isSelected = option.date == date
        return Button {
            onChange(option.date)
            onDone()
        } label: {
            HStack {
                Text(TimeOptions.text(option.date)).monospacedDigit()
                Spacer(minLength: 8)
                if let duration = option.duration {
                    Text(duration).foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                }
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(hovered == option.date ? 0.08 : 0)))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isOver in
            if isOver { hovered = option.date } else if hovered == option.date { hovered = nil }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Use the time while it's typed, so it isn't lost by clicking elsewhere.
    private func type(_ newText: String) {
        guard newText != text else { return }
        (text, isEdited) = (newText, true)
        onChange(options.read(newText, current: original) ?? original)
    }

    private func submit() {
        if isEdited, options.read(text, current: original) == nil { return NSSound.beep() }
        onDone()
    }

    private func move(down: Bool) {
        let dates = options.options.map(\.date)
        guard let next = down ? dates.first(where: { $0 > date }) : dates.last(where: { $0 < date }) else { return NSSound.beep() }
        text = TimeOptions.text(next)
        (original, isEdited) = (next, false)
        onChange(next)
    }
}
