import SwiftUI
import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// MARK: - Dataset Models
struct SupportResponse: Identifiable {
    let id = UUID()
    let userMessage: String
    let botResponse: String
    let followUpQuestion: String
    let intentTopic: String
    let riskLevel: String
    let tags: [String]
    
    init(userMessage: String, botResponse: String, followUpQuestion: String, intentTopic: String, riskLevel: String, tags: [String]) {
        self.userMessage = userMessage
        self.botResponse = botResponse
        self.followUpQuestion = followUpQuestion
        self.intentTopic = intentTopic
        self.riskLevel = riskLevel
        self.tags = tags
    }
}

// MARK: - Dataset Manager
class DatasetManager: ObservableObject {
    @Published var supportResponses: [SupportResponse] = []
    private let fileName = "support_responses"
    
    init() {
        loadDataset()
    }
    
    private func loadDataset() {
        guard let path = Bundle.main.path(forResource: fileName, ofType: "csv") else {
            print("Could not find \(fileName).csv in bundle")
            return
        }
        
        do {
            let content = try String(contentsOfFile: path)
            parseCSV(content: content)
        } catch {
            print("Error reading CSV file: \(error)")
        }
    }
    
    private func parseCSV(content: String) {
        let lines = content.components(separatedBy: .newlines)
        guard lines.count > 1 else { return }
        
        for i in 1..<lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            
            let columns = parseCSVLine(line)
            guard columns.count >= 6 else { continue }
            
            let response = SupportResponse(
                userMessage: columns[0],
                botResponse: columns[1],
                followUpQuestion: columns[2],
                intentTopic: columns[3],
                riskLevel: columns[4],
                tags: columns[5].split(separator: ",").map { String($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            )
            supportResponses.append(response)
        }
    }
    
    private func parseCSVLine(_ line: String) -> [String] {
        var columns: [String] = []
        var currentColumn = ""
        var insideQuotes = false
        var i = line.startIndex
        
        while i < line.endIndex {
            let char = line[i]
            if char == "\"" {
                insideQuotes.toggle()
            } else if char == "\t" && !insideQuotes {
                columns.append(currentColumn.trimmingCharacters(in: .whitespacesAndNewlines))
                currentColumn = ""
            } else {
                currentColumn.append(char)
            }
            i = line.index(after: i)
        }
        columns.append(currentColumn.trimmingCharacters(in: .whitespacesAndNewlines))
        return columns
    }
    
    func findBestMatch(for userInput: String) -> SupportResponse? {
        let lowercaseInput = userInput.lowercased()
        var bestMatch: SupportResponse?
        var highestScore = 0.0
        
        for response in supportResponses {
            let score = calculateSimilarity(userInput: lowercaseInput,
                                            responseMessage: response.userMessage.lowercased())
            if score > highestScore && score > 0.3 {
                highestScore = score
                bestMatch = response
            }
        }
        return bestMatch
    }
    
    private func calculateSimilarity(userInput: String, responseMessage: String) -> Double {
        let userWords = Set(userInput.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty })
        let responseWords = Set(responseMessage.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty })
        
        let intersection = userWords.intersection(responseWords)
        let union = userWords.union(responseWords)
        return union.isEmpty ? 0.0 : Double(intersection.count) / Double(union.count)
    }
}

// MARK: - OpenAI Types
struct ChatMessage: Identifiable, Hashable {
    let id = UUID()
    let role: String
    let content: String
}

struct ChatCompletionRequest: Codable {
    let model: String
    let messages: [OpenAIMessage]
}

struct OpenAIMessage: Codable {
    let role: String
    let content: String
}

struct ChatCompletionResponse: Codable {
    struct Choice: Codable {
        struct Message: Codable {
            let role: String
            let content: String
        }
        let index: Int
        let message: Message
        let finish_reason: String?
    }
    let id: String
    let object: String
    let created: Int
    let model: String
    let choices: [Choice]
}

// MARK: - Enhanced OpenAI Service
final class EnhancedOpenAIService {
    static let shared = EnhancedOpenAIService()
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    private let datasetManager = DatasetManager()
    
    private var apiKey: String? {
        let raw = Bundle.main.object(forInfoDictionaryKey: "OPENAI_API_KEY") as? String
        return raw?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    func send(messages: [ChatMessage], systemPrompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        if let lastMessage = messages.last,
           let match = datasetManager.findBestMatch(for: lastMessage.content) {
            let response = "\(match.botResponse)\n\n\(match.followUpQuestion)"
            completion(.success(response))
            return
        }
        sendToOpenAI(messages: messages, systemPrompt: systemPrompt, completion: completion)
    }
    
    private func sendToOpenAI(messages: [ChatMessage], systemPrompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard let key = apiKey, key.hasPrefix("sk-") else {
            completion(.failure(NSError(domain: "OpenAIService",
                                        code: -1001,
                                        userInfo: [NSLocalizedDescriptionKey: "Missing/invalid API key. Add OPENAI_API_KEY to Info.plist."])))
            return
        }
        
        var payloadMessages: [OpenAIMessage] = [OpenAIMessage(role: "system", content: systemPrompt)]
        payloadMessages += messages.map { OpenAIMessage(role: $0.role, content: $0.content) }
        
        let requestBody = ChatCompletionRequest(model: "gpt-4o-mini", messages: payloadMessages)
        
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONEncoder().encode(requestBody)
        
        let task = URLSession.shared.dataTask(with: req) { data, response, error in
            if let error = error {
                completion(.failure(error)); return
            }
            guard let data = data else {
                completion(.failure(NSError(domain: "OpenAIService", code: -1,
                                            userInfo: [NSLocalizedDescriptionKey: "Empty response"])))
                return
            }
            struct OpenAIErrorResponse: Codable {
                struct APIError: Codable { let message: String; let type: String? }
                let error: APIError
            }
            do {
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    if let err = try? JSONDecoder().decode(OpenAIErrorResponse.self, from: data) {
                        completion(.failure(NSError(domain: "OpenAIService",
                                                    code: http.statusCode,
                                                    userInfo: [NSLocalizedDescriptionKey: err.error.message])))
                    } else {
                        let raw = String(data: data, encoding: .utf8) ?? "<unreadable>"
                        completion(.failure(NSError(domain: "OpenAIService",
                                                    code: http.statusCode,
                                                    userInfo: [NSLocalizedDescriptionKey: raw])))
                    }
                    return
                }
                
                let decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
                if let content = decoded.choices.first?.message.content {
                    completion(.success(content))
                } else {
                    completion(.failure(NSError(domain: "OpenAIService", code: -2,
                                                userInfo: [NSLocalizedDescriptionKey: "No choices in response"])))
                }
            } catch {
                let raw = String(data: data, encoding: .utf8) ?? ""
                print("Decode error: \(error)\nRAW: \(raw)")
                completion(.failure(error))
            }
        }
        task.resume()
    }
}

// MARK: - Welcome/Onboarding View
struct WelcomeView: View {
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
            
            VStack(spacing: 24) {
                Spacer()
                
                Image(systemName: "ear.fill")
                    .font(.system(size: 100))
                    .foregroundColor(Color(red: 100/255, green: 60/255, blue: 140/255))
                    .opacity(logoOpacity)
                
                Text("Welcome to HearMee")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .opacity(textOpacity)
                
                Text("A safe space to share, connect, and heal. You're heard here")
                    .font(.system(size: 18))
                    .foregroundColor(.textSecondary)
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
                                .foregroundColor(.primary)
                                .padding()
                        }
                        .transition(.opacity)
                    }
                }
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

// MARK: - Password Manager
final class PasswordManager: ObservableObject {
    @Published var isAuthenticated = false
    
    private let passwordKey = "HearMeAppPassword"
    
    var hasPasswordSet: Bool {
        return UserDefaults.standard.string(forKey: passwordKey) != nil
    }
    
    func setPassword(_ password: String) {
        UserDefaults.standard.set(password, forKey: passwordKey)
    }
    
    func verifyPassword(_ password: String) -> Bool {
        guard let savedPassword = UserDefaults.standard.string(forKey: passwordKey) else {
            return false
        }
        return savedPassword == password
    }
    
    func authenticate(with password: String) {
        if verifyPassword(password) {
            isAuthenticated = true
        }
    }
    
    func logout() {
        isAuthenticated = false
    }
    
    enum ChangePasswordError: LocalizedError {
        case notSet, wrongCurrent, tooShort, mismatch
        var errorDescription: String? {
            switch self {
            case .notSet: return "No password has been set yet."
            case .wrongCurrent: return "Your current password is incorrect."
            case .tooShort: return "New password must be 6 digits."
            case .mismatch: return "New passwords do not match."
            }
        }
    }
    
    func changePassword(current: String, new: String, confirm: String) -> ChangePasswordError? {
        guard hasPasswordSet else { return .notSet }
        guard verifyPassword(current) else { return .wrongCurrent }
        guard new.count == 6, new.allSatisfy({ $0.isNumber }) else { return .tooShort }
        guard new == confirm else { return .mismatch }
        setPassword(new)
        return nil
    }
}

// MARK: - Password Setup View
struct PasswordSetupView: View {
    @ObservedObject var passwordManager: PasswordManager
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
            VStack(spacing: 30) {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 60))
                        .foregroundColor(.hearMeePrimary)
                    Text("Secure Your HearMe")
                        .font(.title2).fontWeight(.bold)
                    Text("Create a 6-digit password to protect your conversations")
                        .font(.body).foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Create Password").font(.headline)
                        SecureField("Enter 6-digit password", text: $password)
                            .keyboardType(.numberPad)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .onChange(of: password) { _, newValue in
                                if newValue.count > 6 { password = String(newValue.prefix(6)) }
                                password = password.filter(\.isNumber)
                            }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Confirm Password").font(.headline)
                        SecureField("Confirm 6-digit password", text: $confirmPassword)
                            .keyboardType(.numberPad)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .onChange(of: confirmPassword) { _, newValue in
                                if newValue.count > 6 { confirmPassword = String(newValue.prefix(6)) }
                                confirmPassword = confirmPassword.filter(\.isNumber)
                            }
                    }
                }
                Button("Set Password") { setupPassword() }
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(isValidPassword ? Color.purple : Color.gray)
                    .cornerRadius(12)
                    .disabled(!isValidPassword)
                if showError {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
            .padding()
        }
    }
    
    private var isValidPassword: Bool {
        password.count == 6 &&
        confirmPassword.count == 6 &&
        password == confirmPassword &&
        password.allSatisfy { $0.isNumber }
    }
    
    private func setupPassword() {
        guard isValidPassword else {
            showError = true
            errorMessage = "Passwords must be 6 digits and match"
            return
        }
        passwordManager.setPassword(password)
        passwordManager.isAuthenticated = true
    }
}

// MARK: - Password Entry View
struct PasswordEntryView: View {
    @ObservedObject var passwordManager: PasswordManager
    @State private var enteredPassword = ""
    @State private var showError = false
    @State private var attemptCount = 0
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack(spacing: 30) {
                VStack(spacing: 16) {
                    Image(systemName: "lock")
                        .font(.system(size: 60))
                        .foregroundColor(.hearMeePrimary)
                    Text("Welcome Back to HearMee")
                        .font(.title2).fontWeight(.bold)
                    Text("Enter your 6-digit password to continue")
                        .font(.body).foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 20) {
                    HStack(spacing: 12) {
                        ForEach(0..<6, id: \.self) { index in
                            Circle()
                                .fill(index < enteredPassword.count ? Color.purple : Color.gray.opacity(0.3))
                                .frame(width: 16, height: 16)
                        }
                    }
                    VStack(spacing: 12) {
                        ForEach(0..<3) { row in
                            HStack(spacing: 20) {
                                ForEach(1..<4) { col in
                                    let number = row * 3 + col
                                    NumberButton(number: "\(number)") {
                                        addDigit("\(number)")
                                    }
                                }
                            }
                        }
                        HStack(spacing: 20) {
                            Button(action: {}) {
                                Text("").frame(width: 60, height: 60)
                            }
                            .disabled(true)
                            .opacity(0)
                            
                            NumberButton(number: "0") { addDigit("0") }
                            
                            Button(action: deleteDigit) {
                                Image(systemName: "delete.left")
                                    .font(.title2)
                                    .foregroundColor(.hearMeePrimary)
                                    .frame(width: 60, height: 60)
                                    .background(Color.white.opacity(0.8))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding()
                }
                if showError {
                    Text("Incorrect password. Try again.")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
            .padding()
        }
    }
    
    private func addDigit(_ digit: String) {
        guard enteredPassword.count < 6 else { return }
        enteredPassword += digit
        if enteredPassword.count == 6 { checkPassword() }
    }
    private func deleteDigit() {
        if !enteredPassword.isEmpty { enteredPassword.removeLast() }
        showError = false
    }
    private func checkPassword() {
        if passwordManager.verifyPassword(enteredPassword) {
            passwordManager.isAuthenticated = true
        } else {
            showError = true
            attemptCount += 1
            enteredPassword = ""
        }
    }
}

// MARK: - Number Button Component
struct NumberButton: View {
    let number: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(number)
                .font(.title2)
                .fontWeight(.medium)
                .foregroundColor(.primary)
                .frame(width: 60, height: 60)
                .background(Color.white.opacity(0.8))
                .clipShape(Circle())
        }
    }
}

// MARK: - Threads Models (WITH FIRESTORE ID)
final class Comment: Identifiable, ObservableObject {
    let id = UUID()
    let text: String
    @Published var replies: [Comment]
    @Published var likes: Int
    @Published var isLiked: Bool = false
    @Published var isReported: Bool = false
    
    init(text: String, replies: [Comment] = [], likes: Int = 0) {
        self.text = text
        self.replies = replies
        self.likes = likes
    }
    
    func toDictionary() -> [String: Any] {
        return [
            "text": text,
            "likes": likes,
            "replies": replies.map { $0.toDictionary() }
        ]
    }
    
    static func fromDictionary(_ dict: [String: Any]) -> Comment? {
        guard let text = dict["text"] as? String else { return nil }
        let likes = dict["likes"] as? Int ?? 0
        let repliesData = dict["replies"] as? [[String: Any]] ?? []
        let replies = repliesData.compactMap { Comment.fromDictionary($0) }
        return Comment(text: text, replies: replies, likes: likes)
    }
}

final class Thread: Identifiable, ObservableObject {
    let id = UUID()
    var firestoreID: String?
    let title: String
    @Published var comments: [Comment]
    
    init(title: String, comments: [Comment] = [], firestoreID: String? = nil) {
        self.title = title
        self.comments = comments
        self.firestoreID = firestoreID
    }
    
    var lastActivity: Date { Date() }
    var commentCount: Int { comments.count }
    var previewText: String {
        if let firstComment = comments.first {
            let preview = firstComment.text.prefix(50)
            return preview.count < firstComment.text.count ? "\(preview)..." : String(preview)
        }
        return "No comments yet"
    }
    
    func toDictionary() -> [String: Any] {
        return [
            "title": title,
            "comments": comments.map { $0.toDictionary() },
            "createdAt": FieldValue.serverTimestamp()
        ]
    }
    
    static func fromFirestore(id: String, data: [String: Any]) -> Thread? {
        guard let title = data["title"] as? String else { return nil }
        let commentsData = data["comments"] as? [[String: Any]] ?? []
        let comments = commentsData.compactMap { Comment.fromDictionary($0) }
        return Thread(title: title, comments: comments, firestoreID: id)
    }
}

// MARK: - Thread Store (WITH FIRESTORE INTEGRATION)
final class ThreadStore: ObservableObject {
    @Published var threads: [Thread] = []
    @Published var isLoading = true
    private let db = Firestore.firestore()
    
    init() {
        loadThreadsFromFirestore()
    }
    
    func loadThreadsFromFirestore() {
        isLoading = true
        db.collection("threads").order(by: "createdAt", descending: true).getDocuments { snapshot, error in
            DispatchQueue.main.async {
                self.isLoading = false
                if let error = error {
                    print("❌ Error loading threads: \(error.localizedDescription)")
                    return
                }
                
                guard let documents = snapshot?.documents else {
                    print("No threads found")
                    return
                }
                
                self.threads = documents.compactMap { doc in
                    Thread.fromFirestore(id: doc.documentID, data: doc.data())
                }
                print("✅ Loaded \(self.threads.count) threads from Firestore")
            }
        }
    }
    
    func addThread(_ thread: Thread) async throws {
        let ref = try await db.collection("threads").addDocument(data: thread.toDictionary())
        
        DispatchQueue.main.async {
            thread.firestoreID = ref.documentID
            self.threads.insert(thread, at: 0)
        }
        print("✅ Thread added with ID: \(ref.documentID)")
    }
    
    func updateThread(_ thread: Thread) async throws {
        guard let firestoreID = thread.firestoreID else {
            print("❌ Cannot update thread without Firestore ID")
            return
        }
        
        try await db.collection("threads").document(firestoreID).setData(thread.toDictionary())
        print("✅ Thread updated: \(firestoreID)")
    }
    
    func deleteThread(_ thread: Thread) async throws {
        guard let firestoreID = thread.firestoreID else {
            print("❌ Cannot delete thread without Firestore ID")
            return
        }
        
        try await db.collection("threads").document(firestoreID).delete()
        
        DispatchQueue.main.async {
            self.threads.removeAll { $0.id == thread.id }
        }
        print("✅ Thread deleted: \(firestoreID)")
    }
}
// MARK: - Disclaimer pop up view
struct DisclaimerModalView: View {
    
    @Binding var checked: Bool
    var onContinue: () -> Void
    
    private let privacyURL = URL(
        string: "https://sore-oval-2e6.notion.site/HearMee-Support-Center-21347b50551a80b7b711c9e245d8ebb8"
    )!
    
    var body: some View {
        
        ScrollView {
            
            VStack(alignment: .leading, spacing: 18) {
                
                // Title
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title2)
                        .foregroundColor(.hearMeePrimary)
                    
                    Text("How HearMee Works")
                        .font(.headline)
                        .bold()
                }
                
                // AI disclosure
                Text("Your messages will be sent to and processed by OpenAI, a third-party AI service, to generate supportive responses. By continuing, you consent to this data processing.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                
                // Therapy disclaimer
                Text("HearMee is not a replacement for professional therapy, medical advice, or crisis support.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                
                // Privacy reminder
                Text("Please avoid sharing personal information such as your full name, address, phone number, or location in your messages.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                
                // Privacy policy link
                Link("Read our Privacy Policy", destination: privacyURL)
                    .font(.body.weight(.semibold))
                
                // Consent toggle
                Toggle(isOn: $checked) {
                    Text("I understand that my messages will be sent to OpenAI and I agree to this data processing.")
                        .font(.body)
                        .bold()
                }
                .toggleStyle(.switch)
                
                // Continue button
                Button {
                    onContinue()
                } label: {
                    Text("Agree and Continue")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .foregroundColor(.white)
                        .background(checked ? Color.purple : Color.gray)
                        .cornerRadius(12)
                }
                .disabled(!checked)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
// MARK: - Safety Banner
struct SafetyBannerView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.headline)
                Text("If you're in immediate danger, call 911 or your local emergency number.")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(.white.opacity(0.95))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 139/255, green: 0/255, blue: 0/255).opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal)
        .padding(.top, 8)
    }
}

// MARK: - Enhanced Chat Bot View
struct EnhancedChatBotView: View {
    @State private var convo: [ChatMessage] = []
    @State private var inputText: String = ""
    @State private var isSending = false
    @StateObject private var datasetManager = DatasetManager()
    
    @State private var showDisclaimer = false
    @AppStorage("HasShownChatDisclaimer") private var hasShownDisclaimer = false
    @State private var acknowledgeChecked = false
    
    private let systemPrompt = """
    You are a compassionate, youth-friendly support companion. Offer empathetic, practical guidance for bullying, toxic relationships, sexual assault, domestic violence, and teen dating violence. Gently flag red/orange flags, suggest safety planning, and encourage reaching out to trusted adults or professional resources when appropriate. Be warm, non-judgmental, and clear. Speak like a young adult so that you can relate to the user but also be a mature and trusted adult. Also make sure you ask follow up questions so it is more of a conversation rather than just a search engine. You should also not add "*" or any other symbols. Also do not mention anything about feelings. You is NOT a therapist. Also do not offer unsolicited advice. 
    
    If no specific dataset response is found, provide general supportive guidance while maintaining the same caring tone.
    """
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack(spacing: 8) {
                SafetyBannerView()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(convo) { msg in
                            HStack {
                                if msg.role == "assistant" {
                                    Text(msg.content)
                                        .padding(10)
                                        .background(Color.white)
                                        .cornerRadius(12)
                                        .foregroundColor(.black)
                                        .frame(maxWidth: UIScreen.main.bounds.width * 0.75, alignment: .leading)
                                    Spacer(minLength: 0)
                                } else {
                                    Spacer(minLength: 0)
                                    Text(msg.content)
                                        .padding(10)
                                        .background(Color.purple.opacity(0.2))
                                        .cornerRadius(12)
                                        .foregroundColor(.black)
                                        .frame(maxWidth: UIScreen.main.bounds.width * 0.75, alignment: .trailing)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: msg.role == "assistant" ? .leading : .trailing)
                        }
                    }
                    .padding()
                }
                
                Divider()
                
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Type a message...", text: $inputText, axis: .vertical)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .disabled(isSending)
                    
                    Button {
                        sendMessage()
                    } label: {
                        Image(systemName: isSending ? "hourglass" : "paperplane.fill")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.purple)
                            .clipShape(Circle())
                    }
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
            }
        }
        .onAppear {
            if convo.isEmpty {
                let welcomeMessage = "Hi! I'm here to support you. I have specialized knowledge to help with difficult situations you might be facing. What would you like to talk about?"
                convo.append(ChatMessage(role: "assistant", content: welcomeMessage))
            }
            if !hasShownDisclaimer {
                acknowledgeChecked = false
                showDisclaimer = true
            }
        }
        .sheet(isPresented: $showDisclaimer) {
            DisclaimerModalView(
                checked: $acknowledgeChecked,
                onContinue: {
                    hasShownDisclaimer = true
                    showDisclaimer = false
                }
            )
            .presentationDetents([.fraction(0.45), .medium])
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled(!acknowledgeChecked)
        }
    }
    
    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        
        inputText = ""
        convo.append(ChatMessage(role: "user", content: text))
        isSending = true
        
        EnhancedOpenAIService.shared.send(messages: convo, systemPrompt: systemPrompt) { result in
            DispatchQueue.main.async {
                self.isSending = false
                switch result {
                case .success(let reply):
                    self.convo.append(ChatMessage(role: "assistant", content: reply))
                case .failure(let err):
                    self.convo.append(ChatMessage(role: "assistant", content:
                        "Sorry — I couldn't reach the server.\n\(err.localizedDescription)\n(Check the console for details.)"))
                }
            }
        }
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @ObservedObject var passwordManager: PasswordManager
    
    @State private var current = ""
    @State private var newPass = ""
    @State private var confirm = ""
    @State private var message: String?
    @State private var isError = false
    @Environment(\.dismiss) private var dismiss
    
    private var canSubmit: Bool {
        !current.isEmpty && newPass.count == 6 && confirm.count == 6
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Change Password")) {
                    SecureField("Current 6-digit password", text: $current)
                        .keyboardType(.numberPad)
                        .onChange(of: current) { _, v in limitToSix(&current, v) }
                    
                    SecureField("New 6-digit password", text: $newPass)
                        .keyboardType(.numberPad)
                        .onChange(of: newPass) { _, v in limitToSix(&newPass, v) }
                    
                    SecureField("Confirm new password", text: $confirm)
                        .keyboardType(.numberPad)
                        .onChange(of: confirm) { _, v in limitToSix(&confirm, v) }
                    
                    Button("Update Password") {
                        let err = passwordManager.changePassword(current: current, new: newPass, confirm: confirm)
                        if let err = err {
                            message = err.localizedDescription
                            isError = true
                        } else {
                            message = "Password updated successfully."
                            isError = false
                            current = ""; newPass = ""; confirm = ""
                        }
                    }
                    .disabled(!canSubmit)
                }
                
                if let message = message {
                    Section {
                        Text(message)
                            .foregroundColor(isError ? .red : .green)
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
    
    private func limitToSix(_ binding: inout String, _ value: String) {
        if value.count > 6 { binding = String(value.prefix(6)) }
        binding = binding.filter(\.isNumber)
    }
}

// MARK: - Thread Row View
struct ThreadRowView: View {
    @ObservedObject var thread: Thread
    @ObservedObject var store: ThreadStore
    
    var body: some View {
        NavigationLink(destination: ThreadDetailView(thread: thread, store: store)) {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.title2)
                        .foregroundColor(.hearMeePrimary)
                        .frame(width: 24, height: 24)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(thread.title)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                        Text(thread.previewText)
                            .font(.system(size: 14))
                            .foregroundColor(.textSecondary)
                            .lineLimit(2)
                        HStack(spacing: 16) {
                            Label("\(thread.commentCount)", systemImage: "message")
                                .font(.caption)
                                .foregroundColor(.hearMeePrimary)
                            Label("just now", systemImage: "clock")
                                .font(.caption)
                                .foregroundColor(.textSecondary)
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.8))
                .shadow(color: Color.purple.opacity(0.1), radius: 2, x: 0, y: 1)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

// MARK: - Search Bar
struct SearchBar: View {
    @Binding var text: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.textSecondary)
            TextField("Search threads...", text: $text)
                .textFieldStyle(PlainTextFieldStyle())
            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.textSecondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.8))
        .cornerRadius(10)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Empty State View
struct EmptyThreadsView: View {
    @Binding var showingNewThread: Bool
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60))
                .foregroundColor(.purple.opacity(0.6))
            VStack(spacing: 8) {
                Text("No Threads Yet")
                    .font(.title2).fontWeight(.semibold)
                Text("Start your first conversation by creating a new thread")
                    .font(.body).foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            Button(action: { showingNewThread = true }) {
                HStack { Image(systemName: "plus"); Text("Create Thread") }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.purple)
                    .cornerRadius(25)
            }
        }
        .padding()
    }
}

// MARK: - Thread Detail View (WITH FIRESTORE SYNC)
struct ThreadDetailView: View {
    @ObservedObject var thread: Thread
    @ObservedObject var store: ThreadStore
    @State private var newCommentText: String = ""
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(thread.comments) { comment in
                            CommentView(comment: comment, onDelete: {
                                if let index = thread.comments.firstIndex(where: { $0.id == comment.id }) {
                                    thread.comments.remove(at: index)
                                    Task {
                                        try? await store.updateThread(thread)
                                    }
                                }
                            }, onUpdate: {
                                Task {
                                    try? await store.updateThread(thread)
                                }
                            }, indentLevel: 0)
                        }
                    }
                    .padding(.horizontal)
                }
                Divider()
                HStack {
                    TextField("Add a comment", text: $newCommentText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Post") {
                        let newComment = Comment(text: newCommentText)
                        thread.comments.append(newComment)
                        newCommentText = ""
                        Task {
                            try? await store.updateThread(thread)
                        }
                    }
                    .font(.system(size: 18, design: .rounded))
                    .accentColor(.hearMeePrimary)
                    .disabled(newCommentText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding()
            }
        }
        .navigationTitle(thread.title)
    }
}

// MARK: - Comment View (WITH FIRESTORE SYNC)
struct CommentView: View {
    @ObservedObject var comment: Comment
    var onDelete: (() -> Void)? = nil
    var onUpdate: (() -> Void)? = nil
    var indentLevel: Int = 0
    @State private var replyText: String = ""
    @State private var isReplying: Bool = false
    @State private var showReplies: Bool = false
    @State private var showReportAlert: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(comment.text)
                .font(.body)
                .foregroundColor(.primary)
            HStack(spacing: 20) {
                Button(action: {
                    if comment.isLiked { comment.likes -= 1 } else { comment.likes += 1 }
                    comment.isLiked.toggle()
                    onUpdate?()
                }) {
                    Label("\(comment.likes)", systemImage: comment.isLiked ? "heart.fill" : "heart")
                        .foregroundColor(comment.isLiked ? .red : .purple)
                }
                .buttonStyle(BorderlessButtonStyle())
                
                Button("Reply") { isReplying.toggle() }
                    .buttonStyle(BorderlessButtonStyle())
                    .foregroundColor(.hearMeePrimary)
                
                Button("Report") { showReportAlert = true }
                    .buttonStyle(BorderlessButtonStyle())
                    .foregroundColor(.orange)
                    .alert(isPresented: $showReportAlert) {
                        Alert(
                            title: Text("Reported"),
                            message: Text("Thank you. This comment has been reported."),
                            dismissButton: .default(Text("OK")) {
                                comment.isReported = true
                                onUpdate?()
                            }
                        )
                    }
                
                if let onDelete = onDelete {
                    Button("Delete") { onDelete() }
                        .buttonStyle(BorderlessButtonStyle())
                        .foregroundColor(.red)
                }
            }
            .font(.subheadline)
            
            if isReplying {
                VStack(alignment: .leading) {
                    TextField("Write a reply...", text: $replyText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Post Reply") {
                        let newReply = Comment(text: replyText)
                        comment.replies.append(newReply)
                        replyText = ""
                        isReplying = false
                        showReplies = true
                        onUpdate?()
                    }
                    .font(.system(size: 16, design: .rounded))
                    .accentColor(.hearMeePrimary)
                    .disabled(replyText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.top, 4)
            }
            
            if !comment.replies.isEmpty {
                Button(showReplies ? "Hide Replies" : "Show Replies") { showReplies.toggle() }
                    .font(.footnote)
                    .foregroundColor(.hearMeePrimary)
                if showReplies {
                    ForEach(comment.replies) { reply in
                        CommentView(comment: reply, onDelete: {
                            if let index = comment.replies.firstIndex(where: { $0.id == reply.id }) {
                                comment.replies.remove(at: index)
                                onUpdate?()
                            }
                        }, onUpdate: onUpdate, indentLevel: indentLevel + 1)
                    }
                }
            }
        }
        .padding(8)
        .padding(.leading, CGFloat(indentLevel) * 20)
        .background(Color.purple.opacity(0.1))
        .cornerRadius(10)
    }
}

// MARK: - New Thread View (WITH FIRESTORE)
struct NewThreadView: View {
    @ObservedObject var store: ThreadStore
    @State private var threadTitle: String = ""
    @State private var firstComment: String = ""
    @State private var isSaving = false
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            ZStack {
                LinearGradient(
                    gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Thread Title").font(.headline)
                        TextField("What would you like to discuss?", text: $threadTitle)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("First Comment (Optional)").font(.headline)
                        TextField("Share your thoughts...", text: $firstComment, axis: .vertical)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .frame(minHeight: 80)
                    }
                    Spacer()
                    Button("Create Thread") {
                        createThread()
                    }
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background((threadTitle.trimmingCharacters(in: .whitespaces).isEmpty || isSaving) ? Color.gray : Color.purple)
                    .cornerRadius(12)
                    .disabled(threadTitle.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)
                    
                    if isSaving {
                        HStack {
                            Spacer()
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle())
                            Text("Saving...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("New Thread")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { presentationMode.wrappedValue.dismiss() }
                        .disabled(isSaving)
                }
            }
        }
    }
    
    private func createThread() {
        isSaving = true
        Task {
            let newThread = Thread(title: threadTitle)
            if !firstComment.trimmingCharacters(in: .whitespaces).isEmpty {
                newThread.comments.append(Comment(text: firstComment))
            }
            
            do {
                try await store.addThread(newThread)
                await MainActor.run {
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                print("❌ Error creating thread: \(error.localizedDescription)")
                await MainActor.run {
                    isSaving = false
                }
            }
        }
    }
}

// MARK: - Main App View
struct ContentView: View {
    @StateObject private var passwordManager = PasswordManager()
    @StateObject private var store = ThreadStore()
    @State private var searchText = ""
    @State private var showingNewThread = false
    @State private var showingSettings = false
    @AppStorage("HasSeenWelcome") private var hasSeenWelcome = false
    
    private var filteredThreads: [Thread] {
        if searchText.isEmpty { return store.threads }
        return store.threads.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }
    
    var body: some View {
        Group {
            if !hasSeenWelcome {
                WelcomeView(hasSeenWelcome: $hasSeenWelcome)
            } else if !passwordManager.isAuthenticated {
                if passwordManager.hasPasswordSet {
                    PasswordEntryView(passwordManager: passwordManager)
                } else {
                    PasswordSetupView(passwordManager: passwordManager)
                }
            } else {
                mainAppView
            }
        }
    }
    
    private var mainAppView: some View {
        TabView {
            NavigationView {
                ZStack {
                    LinearGradient(
                        gradient: Gradient(colors: [Color.gradientTop, Color.gradientBottom]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                    
                    if store.isLoading {
                        VStack(spacing: 16) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .purple))
                                .scaleEffect(1.5)
                            Text("Loading threads...")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    } else if store.threads.isEmpty {
                        EmptyThreadsView(showingNewThread: $showingNewThread)
                    } else {
                        VStack(spacing: 0) {
                            SearchBar(text: $searchText)
                            List {
                                ForEach(filteredThreads) { thread in
                                    ThreadRowView(thread: thread, store: store)
                                }
                                .onDelete(perform: deleteThreads)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            }
                            .listStyle(PlainListStyle())
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                        }
                    }
                }
                .navigationTitle("Community Space")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: { passwordManager.logout() }) {
                            Image(systemName: "lock")
                                .font(.title3)
                                .foregroundColor(.hearMeePrimary)
                        }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button(action: { showingSettings = true }) {
                            Image(systemName: "gearshape")
                                .font(.title2)
                                .foregroundColor(.hearMeePrimary)
                        }
                        Button(action: { showingNewThread = true }) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                                .foregroundColor(.hearMeePrimary)
                        }
                    }
                }
                .sheet(isPresented: $showingNewThread) {
                    NewThreadView(store: store)
                }
                .sheet(isPresented: $showingSettings) {
                    SettingsView(passwordManager: passwordManager)
                }
            }
            .tabItem {
                VStack {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 28))
                    Text("Threads")
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            
            EnhancedChatBotView()
                .tabItem {
                    VStack {
                        Image(systemName: "message.circle")
                            .font(.system(size: 30))
                        Text("Ami")
                            .font(.system(size: 16, weight: .bold))
                    }
                }
        }
        .accentColor(.hearMeePrimary)
    }
    
    private func deleteThreads(offsets: IndexSet) {
        offsets.forEach { index in
            let threadToDelete = filteredThreads[index]
            Task {
                do {
                    try await store.deleteThread(threadToDelete)
                } catch {
                    print("❌ Error deleting thread: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
