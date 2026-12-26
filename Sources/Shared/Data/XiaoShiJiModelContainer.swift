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
import OSLog

public enum XiaoShiJiModelContainer {

    private static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "Storage")

    /// 所有模型类型。加模型记得同步加到这里。
    /// 使用 computed property 兼容 Xcode 15.4 严格并发检查（iOS 17 SDK 中 Schema 未标记 Sendable）。
    public static var schema: Schema {
        Schema([
            WisdomRecord.self,
            StoneShelfItem.self,
            ReadingSession.self
        ])
    }

    /// 数据库文件地址（优先 App Group 容器，其次本地 Application Support）。
    public static var storeURL: URL? {
        if let groupURL = AppGroup.containerURL {
            return groupURL
                .appendingPathComponent("Application Support", isDirectory: true)
                .appendingPathComponent("XiaoShiJi.store")
        }
        guard let support = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else {
            return nil
        }
        return support.appendingPathComponent("XiaoShiJi.store")
    }

    /// 共享配置（明确关闭 CloudKit，避免与 @Attribute(.unique) 冲突）。
    public static var configuration: ModelConfiguration {
        if let url = storeURL {
            return ModelConfiguration(
                "XiaoShiJi",
                schema: schema,
                url: url,
                cloudKitDatabase: .none
            )
        }
        return ModelConfiguration(
            "XiaoShiJi",
            schema: schema,
            groupContainer: .none,
            cloudKitDatabase: .none
        )
    }

    /// App 用的主容器（内存里也放一份给预览用）。
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let currentSchema = schema
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(
                schema: currentSchema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
        } else {
            if let url = storeURL {
                let dir = url.deletingLastPathComponent()
                do {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                } catch {
                    logger.error("Failed to create store directory: \(error.localizedDescription, privacy: .public)")
                }
            } else {
                logger.warning("App Group container unavailable; falling back to default local store.")
            }
            config = Self.configuration
        }
        return try ModelContainer(for: currentSchema, configurations: [config])
    }

    /// 预览与测试用的内存容器（一定成功，不碰磁盘）。
    public static func makePreviewContainer() -> ModelContainer {
        do {
            return try makeContainer(inMemory: true)
        } catch {
            fatalError("连内存数据库都建不出来：模型定义有误 (\(error))")
        }
    }

    @MainActor
    public static var preview: ModelContainer { makePreviewContainer() }
}
