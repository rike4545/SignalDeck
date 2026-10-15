//
//  SafariWebView.swift
//  SignalDeck
//
//  Created by Bryan on 12/11/25.
//


//  SafariWebView.swift
//  SignalDeck
//
//  Simple wrapper for SFSafariViewController.
//

import SwiftUI
import SafariServices

struct SafariWebView: UIViewControllerRepresentable {

    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {
        // Nothing to update.
    }
}
