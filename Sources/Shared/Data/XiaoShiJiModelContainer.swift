//
//  XiaoShiJiModelContainer.swift
//
//  唯一的数据库入口。App 与小组件都从这里拿容器，schema 与配置只写一遍。
//
//  存储位置（按优先级）：
//   1. App Group 容器里的 Application Support/XiaoShiJi.store —— App 与小组件共享；
//   2. 拿不到 App Group 时退回 App 自己的 Application Support（比如没在账号里开通 App Group 时）。
//  两者都是本地文件，**没有 CloudKit、没有网络同步**（离线优先）。
//

import Foundation
import SwiftData

public enum XiaoShiJiModelContainer {

    /// 所有模型类型。加模型记得同步加到这里。
    public static let schema = Schema([
        WisdomRecord.self,
        StoneShelfItem.self,
        ReadingSession.self
    ])

    /// 数据库文件地址（App Group 可用时）。
    public static var storeURL: URL? {
        let base: URL
        if let groupURL = AppGroup.containerURL {
            base = groupURL.appendingPathComponent("Application Support", isDirectory: true)
        } else {
            let support = try? FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: false
            )
            guard let support else { return nil }
            base = support
        }
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("XiaoShiJi.store")
    }

    /// 共享配置。
    public static var configuration: ModelConfiguration {
        if let url = storeURL {
            return ModelConfiguration("XiaoShiJi", schema: schema, url: url)
        }
        return ModelConfiguration("XiaoShiJi", schema: schema)
    }

    /// App 用的主容器（内存里也放一份给预览用）。
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else {
            config = Self.configuration
        }
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// 预览与测试用的内存容器（一定成功，不碰磁盘）。
    public static func makePreviewContainer() -> ModelContainer {
        (try? ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )) ?? {
            fatalError("连内存数据库都建不出来：模型定义有误")
        }()
    }

    @MainActor
    public static var preview: ModelContainer { makePreviewContainer() }
}
