import WidgetKit
import SwiftUI

@main
struct FocusWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusTodayWidget()
        FocusTasksWidget()
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { FocusAlarmActivity() }
        #endif
    }
}
