//
//  HistoryHealthDataView.swift
//  HealthKeeper
//

import SwiftUI

struct HistoryHealthDataView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "暂无记录",
                systemImage: "clock.arrow.circlepath",
                description: Text("此功能即将上线。")
            )
            .navigationTitle("历史健康数据")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

#Preview {
    HistoryHealthDataView()
}
