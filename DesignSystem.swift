//
//  DesignSystem.swift
//  HearMe
//
//  Created by Home on 10/25/25.
//

import SwiftUI

// MARK: - Accessible Color System
extension Color {
    // WCAG AA Compliant Primary Colors
    static let hearMeePrimary = Color(red: 88/255, green: 28/255, blue: 135/255) // Contrast ratio: 7.8:1 on white
    static let hearMeePrimaryLight = Color(red: 142/255, green: 68/255, blue: 173/255) // For dark backgrounds
    static let hearMeeSecondary = Color(red: 156/255, green: 39/255, blue: 176/255)
    
    // Accessible Text Colors
    static let textPrimary = Color(white: 0.1) // Near black, better than pure black
    static let textSecondary = Color(white: 0.35) // Darker gray for better contrast
    static let textTertiary = Color(white: 0.5)
    
    // Background Colors
    static let backgroundPrimary = Color.white
    static let backgroundSecondary = Color(red: 248/255, green: 248/255, blue: 250/255)
    static let backgroundTertiary = Color(red: 240/255, green: 235/255, blue: 248/255)
    
    // Gradient Colors (adjusted for better contrast)
    static let gradientTop = Color(red: 235/255, green: 225/255, blue: 250/255)
    static let gradientBottom = Color(red: 185/255, green: 160/255, blue: 210/255)
    
    // Semantic Colors
    static let success = Color(red: 16/255, green: 124/255, blue: 16/255) // Darker green
    static let error = Color(red: 197/255, green: 34/255, blue: 31/255) // Darker red
    static let warning = Color(red: 191/255, green: 90/255, blue: 0/255) // Darker orange
    static let info = Color(red: 13/255, green: 60/255, blue: 97/255) // Darker blue
    
    // Interactive States
    static let buttonPrimary = hearMeePrimary
    static let buttonPrimaryPressed = Color(red: 68/255, green: 18/255, blue: 105/255)
    static let buttonDisabled = Color(white: 0.7)
    
    // Chat Message Colors
    static let userMessageBg = Color(red: 235/255, green: 225/255, blue: 250/255)
    static let assistantMessageBg = Color.white
    static let messageBorder = Color(white: 0.9)
}

// MARK: - Typography System
extension Font {
    // Display Fonts (Headers, Titles)
    static let displayLarge = Font.system(size: 34, weight: .bold, design: .rounded)
    static let displayMedium = Font.system(size: 28, weight: .bold, design: .rounded)
    static let displaySmall = Font.system(size: 24, weight: .semibold, design: .rounded)
    
    // Title Fonts
    static let titleLarge = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let titleMedium = Font.system(size: 18, weight: .semibold, design: .rounded)
    static let titleSmall = Font.system(size: 16, weight: .semibold, design: .rounded)
    
    // Body Fonts
    static let bodyLarge = Font.system(size: 17, weight: .regular, design: .default)
    static let bodyMedium = Font.system(size: 15, weight: .regular, design: .default)
    static let bodySmall = Font.system(size: 13, weight: .regular, design: .default)
    
    // Label Fonts
    static let labelLarge = Font.system(size: 15, weight: .medium, design: .default)
    static let labelMedium = Font.system(size: 13, weight: .medium, design: .default)
    static let labelSmall = Font.system(size: 11, weight: .medium, design: .default)
    
    // Caption Fonts
    static let caption = Font.system(size: 12, weight: .regular, design: .default)
    static let captionBold = Font.system(size: 12, weight: .semibold, design: .default)
}

// MARK: - Dynamic Type Support
struct ScaledFont: ViewModifier {
    @Environment(\.sizeCategory) var sizeCategory
    var size: CGFloat
    var weight: Font.Weight
    var design: Font.Design
    
    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: weight, design: design))
            .lineSpacing(size * 0.25) // Better readability
    }
}

extension View {
    func scaledFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}

// MARK: - Text Styles (Pre-configured combinations)
struct TextStyles {
    struct Heading1: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.displayLarge)
                .foregroundColor(.textPrimary)
                .lineSpacing(4)
        }
    }
    
    struct Heading2: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.displayMedium)
                .foregroundColor(.textPrimary)
                .lineSpacing(3)
        }
    }
    
    struct Heading3: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.titleLarge)
                .foregroundColor(.textPrimary)
                .lineSpacing(2)
        }
    }
    
    struct BodyText: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.bodyLarge)
                .foregroundColor(.textPrimary)
                .lineSpacing(6)
        }
    }
    
    struct SecondaryText: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.bodyMedium)
                .foregroundColor(.textSecondary)
                .lineSpacing(4)
        }
    }
    
    struct CaptionText: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.caption)
                .foregroundColor(.textTertiary)
        }
    }
}

extension View {
    func heading1() -> some View { modifier(TextStyles.Heading1()) }
    func heading2() -> some View { modifier(TextStyles.Heading2()) }
    func heading3() -> some View { modifier(TextStyles.Heading3()) }
    func bodyText() -> some View { modifier(TextStyles.BodyText()) }
    func secondaryText() -> some View { modifier(TextStyles.SecondaryText()) }
    func captionText() -> some View { modifier(TextStyles.CaptionText()) }
}

// MARK: - Button Styles
struct PrimaryButtonStyle: ButtonStyle {
    var isEnabled: Bool = true
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.titleMedium)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isEnabled ?
                          (configuration.isPressed ? Color.buttonPrimaryPressed : Color.buttonPrimary) :
                          Color.buttonDisabled)
            )
            .shadow(color: isEnabled ? Color.hearMeePrimary.opacity(0.3) : Color.clear,
                    radius: configuration.isPressed ? 2 : 8,
                    y: configuration.isPressed ? 1 : 4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.titleMedium)
            .foregroundColor(.hearMeePrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.hearMeePrimary, lineWidth: 2)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(configuration.isPressed ? Color.hearMeePrimary.opacity(0.1) : Color.clear)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Example Usage Views

// Welcome View with New Styles
struct StyledWelcomeView: View {
    @Binding var hasSeenWelcome: Bool
    @State private var logoOpacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var showCloseButton: Bool = false
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 32) {
                Spacer()
                
                Image(systemName: "ear.fill")
                    .font(.system(size: 100))
                    .foregroundColor(.hearMeePrimary)
                    .opacity(logoOpacity)
                    .accessibilityLabel("HearMee logo")
                
                Text("Welcome to HearMee")
                    .heading1()
                    .opacity(textOpacity)
                
                Text("A safe space to share, connect, and heal. You're heard here.")
                    .secondaryText()
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .opacity(textOpacity)
                
                Spacer()
            }
            
            VStack {
                HStack {
                    Spacer()
                    if showCloseButton {
                        Button(action: { hasSeenWelcome = true }) {
                            Image(systemName: "xmark")
                                .font(.title2)
                                .foregroundColor(.textPrimary)
                                .padding()
                                .background(Circle().fill(Color.white.opacity(0.8)))
                        }
                        .accessibilityLabel("Close welcome screen")
                        .transition(.opacity)
                    }
                }
                .padding()
                Spacer()
            }
        }
        .onAppear {
            withAnimation(.easeIn(duration: 1.0)) { logoOpacity = 1 }
            withAnimation(.easeIn(duration: 1.0).delay(0.5)) { textOpacity = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation(.easeIn(duration: 0.3)) { showCloseButton = true }
            }
        }
    }
}

// Password Setup with New Styles
struct StyledPasswordSetupView: View {
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var showError = false
    @State private var errorMessage = ""
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 32) {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 70))
                        .foregroundColor(.hearMeePrimary)
                    
                    Text("Secure Your HearMee")
                        .heading2()
                    
                    Text("Create a 6-digit password to protect your conversations")
                        .secondaryText()
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Create Password")
                            .font(.labelLarge)
                            .foregroundColor(.textPrimary)
                        
                        SecureField("Enter 6-digit password", text: $password)
                            .keyboardType(.numberPad)
                            .font(.bodyLarge)
                            .padding()
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.messageBorder, lineWidth: 1)
                            )
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Confirm Password")
                            .font(.labelLarge)
                            .foregroundColor(.textPrimary)
                        
                        SecureField("Confirm 6-digit password", text: $confirmPassword)
                            .keyboardType(.numberPad)
                            .font(.bodyLarge)
                            .padding()
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.messageBorder, lineWidth: 1)
                            )
                    }
                }
                .padding(.horizontal)
                
                Button("Set Password") {
                    // Action
                }
                .buttonStyle(PrimaryButtonStyle(isEnabled: isValidPassword))
                .disabled(!isValidPassword)
                .padding(.horizontal)
                
                if showError {
                    Text(errorMessage)
                        .font(.bodySmall)
                        .foregroundColor(.error)
                        .padding(.horizontal)
                }
                
                Spacer()
            }
            .padding()
        }
    }
    
    private var isValidPassword: Bool {
        password.count == 6 && confirmPassword.count == 6 && password == confirmPassword
    }
}

// Enhanced Safety Banner with Better Contrast
struct StyledSafetyBanner: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundColor(.white)
                
                Text("If you're in immediate danger, call 911 or your local emergency number.")
                    .font(.labelLarge)
                    .foregroundColor(.white)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 139/255, green: 0/255, blue: 0/255)) // Dark red for emergency
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 4, y: 2)
        .padding(.horizontal)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Emergency alert: If you're in immediate danger, call 911 or your local emergency number")
    }
}

// Thread Row with New Styles
struct StyledThreadRow: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.title2)
                .foregroundColor(.hearMeePrimary)
                .frame(width: 32, height: 32)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Example Thread Title")
                    .font(.titleSmall)
                    .foregroundColor(.textPrimary)
                    .lineLimit(2)
                
                Text("This is a preview of the thread content that shows the first comment...")
                    .font(.bodyMedium)
                    .foregroundColor(.textSecondary)
                    .lineLimit(2)
                
                HStack(spacing: 16) {
                    Label("12", systemImage: "message")
                        .font(.labelSmall)
                        .foregroundColor(.hearMeePrimary)
                    
                    Label("2h ago", systemImage: "clock")
                        .font(.labelSmall)
                        .foregroundColor(.textTertiary)
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white)
                .shadow(color: Color.hearMeePrimary.opacity(0.08), radius: 8, y: 2)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

// Chat Message Bubble with New Styles
struct StyledChatMessage: View {
    let isUser: Bool
    let message: String
    
    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 40) }
            
            Text(message)
                .font(.bodyLarge)
                .foregroundColor(.textPrimary)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(isUser ? Color.userMessageBg : Color.assistantMessageBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.messageBorder, lineWidth: isUser ? 0 : 1)
                )
            
            if !isUser { Spacer(minLength: 40) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isUser ? "You" : "Assistant") said: \(message)")
    }
}

// MARK: - Preview
struct ColorAndFontPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                // Typography Examples
                VStack(alignment: .leading, spacing: 16) {
                    Text("Typography System")
                        .heading1()
                    
                    Text("Heading 2 Style")
                        .heading2()
                    
                    Text("Heading 3 Style")
                        .heading3()
                    
                    Text("Body text with proper line spacing for better readability. This demonstrates how the text flows in paragraphs.")
                        .bodyText()
                    
                    Text("Secondary text for less important information")
                        .secondaryText()
                    
                    Text("Caption text for metadata")
                        .captionText()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                
                Divider()
                
                // Button Examples
                VStack(spacing: 16) {
                    Text("Button Styles")
                        .heading3()
                    
                    Button("Primary Button") { }
                        .buttonStyle(PrimaryButtonStyle())
                    
                    Button("Secondary Button") { }
                        .buttonStyle(SecondaryButtonStyle())
                    
                    Button("Disabled Button") { }
                        .buttonStyle(PrimaryButtonStyle(isEnabled: false))
                        .disabled(true)
                }
                .padding()
                
                Divider()
                
                // Component Examples
                VStack(spacing: 16) {
                    Text("Components")
                        .heading3()
                    
                    StyledSafetyBanner()
                    StyledThreadRow()
                    
                    VStack(spacing: 12) {
                        StyledChatMessage(isUser: false, message: "This is an assistant message")
                        StyledChatMessage(isUser: true, message: "This is a user message")
                    }
                }
            }
            .padding()
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct ColorAndFontPreview_Previews: PreviewProvider {
    static var previews: some View {
        ColorAndFontPreview()
    }
}
