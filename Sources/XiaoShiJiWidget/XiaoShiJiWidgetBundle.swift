//
//  XiaoShiJiWidgetBundle.swift
//
//  Widget Extension 的入口。
//  `@main` 放在 WidgetBundle 上，同时注册「今日小石」与「小石日历」两款手绘风格小组件。
//

import WidgetKit
import SwiftUI

@main
struct XiaoShiJiWidgetBundle: WidgetBundle {
    init() {
        GrugFont.registerIfNeeded()
    }

    var body: some Widget {
        XiaoShiJiWidget()
        XiaoShiJiCalendarWidget()
    }
}
