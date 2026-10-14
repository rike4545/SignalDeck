//
//  SignalDeckUITests.swift
//  SignalDeckUITests
//
//  Created by Bryan on 2/19/26.
//  File Created and Coded by Bryan Carroll, Riverhead, NY.
//  All rights reserved. Copyright 2026.
//

import XCTest

final class SignalDeckUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    /// Xcode's built-in accessibility audit on each tab: contrast, hit-region size, clipped text,
    /// missing labels, and Dynamic Type problems.
    @MainActor
    func testAccessibilityAuditOnEveryTab() throws {
        let app = XCUIApplication()
        app.launch()

        for tab in ["Headlines", "Stacks", "Community", "Saved", "More"] {
            let button = app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing tab: \(tab)")
            button.tap()
            try app.performAccessibilityAudit()
        }
    }

    @MainActor
    func testStacksRunsWithAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()

        let stacks = app.tabBars.buttons["Stacks"]
        XCTAssertTrue(stacks.waitForExistence(timeout: 10))
        stacks.tap()
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped])
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
