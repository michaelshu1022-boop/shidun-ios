//
//  XiaoShiJiWidgetBundle.swift
//
//  Widget Extension 的入口。
//  `@main` 放在 WidgetBundle 上，Widget 本身用 @WidgetBundleBuilder 的 `some Widget` 数组注册，
//  以后再加「石匣」翻页组件时只要在 widgets 里追加。
//

import WidgetKit
import SwiftUI

@main
struct XiaoShiJiWidgetBundle: WidgetBundle {
    var body: some Widget {
        XiaoShiJiWidget()
    }
}
