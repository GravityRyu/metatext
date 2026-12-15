// Copyright © 2021 Metabolist. All rights reserved.

import Charts
import SwiftUI

struct TagUsageChart: View {
    let values: [Int]

    var body: some View {
        Chart {
            ForEach(values.indices, id: \.self) { index in
                LineMark(x: .value("Day", index), y: .value("Uses", values[index]))
                    .foregroundStyle(Color(uiColor: .link))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...max(1, values.count - 1))
        .chartYScale(domain: 0...max(1, values.max() ?? 0))
        .padding(1)
        .accessibilityHidden(true)
    }
}
