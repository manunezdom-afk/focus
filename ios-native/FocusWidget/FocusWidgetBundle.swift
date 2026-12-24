import WidgetKit
import SwiftUI

@main
struct FocusWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusTodayWidget()
        FocusTasksWidget()
        DayActivityWidget()
        if #available(iOS 18.0, *) { TalkToFocusControl() }
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { FocusAlarmActivity() }
        #endif
    }
}
