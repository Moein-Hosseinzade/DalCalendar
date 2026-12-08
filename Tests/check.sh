#!/bin/zsh
set -eu
cd "${0:A:h}/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
plugins="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins"
mkdir -p build/module-cache
compiler=(xcrun swiftc -module-cache-path build/module-cache -plugin-path "$plugins")
sources=(Sources/*.swift)
sources=("${(@)sources:#Sources/App.swift}")
"$compiler[@]" Sources/CalendarModel.swift Sources/ObservancesData.swift Tests/CalendarChecks.swift -o build/CalendarChecks
build/CalendarChecks
for check in AgendaChecks CheckpointRender PopupPlacementChecks DalCalendarChecks AppleSyncChecks WeatherChecks WidgetChecks; do
    "$compiler[@]" -framework WidgetKit "$sources[@]" "Tests/$check.swift" -o "build/$check"
    if [[ $check == CheckpointRender ]]; then
        "build/$check" build/Checkpoint.png
    else
        "build/$check"
    fi
done
widget_views=(WidgetSources/*.swift)
widget_views=("${(@)widget_views:#WidgetSources/DalCalendarWidgetBundle.swift}")
"$compiler[@]" -D DAL_WIDGET_EXTENSION -framework WidgetKit -framework SwiftUI -framework AppIntents \
    Sources/CalendarModel.swift Sources/ObservancesData.swift Sources/CountdownColor.swift Sources/WidgetSnapshot.swift \
    "$widget_views[@]" Tests/WidgetRenderChecks.swift -o build/WidgetRenderChecks
build/WidgetRenderChecks
