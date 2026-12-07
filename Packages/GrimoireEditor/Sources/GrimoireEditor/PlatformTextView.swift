#if os(macOS)
import AppKit

/// The TextKit 2 text view the editor engine drives on this platform.
public typealias PlatformTextView = NSTextView
/// The TextKit 2 layout manager for the platform's text view.
public typealias PlatformTextLayoutManager = NSTextLayoutManager
/// The TextKit 2 content storage for the platform's text view.
public typealias PlatformTextContentStorage = NSTextContentStorage
/// The underline style enum for TextKit 2 rendering attributes on this platform.
public typealias PlatformUnderlineStyle = NSUnderlineStyle
#elseif os(iOS)
import UIKit

/// The TextKit 2 text view the editor engine drives on this platform.
public typealias PlatformTextView = UITextView
/// The TextKit 2 layout manager for the platform's text view.
public typealias PlatformTextLayoutManager = NSTextLayoutManager
/// The TextKit 2 content storage for the platform's text view.
public typealias PlatformTextContentStorage = NSTextContentStorage
/// The underline style enum for TextKit 2 rendering attributes on this platform.
public typealias PlatformUnderlineStyle = NSUnderlineStyle
#endif
