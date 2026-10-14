//
//  SignalDeckUITestsLaunchTests.swift
//  SignalDeckUITests
//
//  Created by Bryan on 2/19/26.
//  File Created and Coded by Bryan Carroll, Riverhead, NY.
//  All rights reserved. Copyright 2026.
//

import XCTest

final class SignalDeckUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        // Insert steps here to perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
