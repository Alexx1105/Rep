//
//  UserPermissions.swift
//  MuscleMemory
//
//  Created by alex haidar on 2/22/25.
//

import Foundation
import Combine
import UserNotifications
import UIKit
import Supabase



@MainActor
final class UserNotificationsPermissions: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published private(set) var deviceToken: Data?
    @Published var pendingMcpNoteID: String?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        self.deviceToken = deviceToken
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("failed to register for remote notifications:", error)
    }

    func registerMcpPushDevice(token: Data) async throws {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let session = try await supabaseDBClient.auth.session
        try Task.checkCancellation()
        let body = [
            "device_token": token.map { String(format: "%02x", $0) }.joined(),
            "bundle_id": bundleID
        ]
        try await supabaseDBClient.functions.invoke("mcp_push_register", options: FunctionInvokeOptions(
            method: .post,
            headers: ["Authorization": "Bearer \(session.accessToken)"],
            body: body
        ))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard Self.mcpNoteID(from: notification.request.content.userInfo) != nil,
              UserDefaults.standard.bool(forKey: "user.signedIn") else { return [] }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let noteID = Self.mcpNoteID(from: response.notification.request.content.userInfo) else { return }
        pendingMcpNoteID = noteID
    }

    private static func mcpNoteID(from userInfo: [AnyHashable: Any]) -> String? {
        guard let rep = userInfo["rep"] as? [String: Any], rep["type"] as? String == "mcp_notes_ready", let noteID = rep["note_id"] as? String, UUID(uuidString: noteID) != nil else { return nil }
        return noteID
    }
}
