import Foundation
import Testing
@testable import Rep

struct ChatGPTConnectionRouteTests {
    @Test(arguments: ["483d5a6e-d2b1-4619-841b-13cd81210481", "wy2oyc3ae573vvf66l6nrbw53ypi43q5"])
    func preservesAuthorizationID(_ id: String) throws {
        let url = try #require(URL(string: "MuscleMemory.KimchiLabs.com://callback?provider=chatgpt&authorization_id=\(id)"))
        #expect(ChatGPTConnectionRoute(url: url)?.id == id)
    }

    @Test func supportsExistingChatGPTLinks() throws {
        let id = "wy2oyc3ae573vvf66l6nrbw53ypi43q5"
        let url = try #require(URL(string: "MuscleMemory.KimchiLabs.com://oauth/chatgpt?authorization_id=\(id)"))
        #expect(ChatGPTConnectionRoute(url: url)?.id == id)
    }

    @Test(arguments: [
        "https://oauth/chatgpt?authorization_id=abc",
        "https://callback?provider=chatgpt&authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://callback/chatgpt?authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://callback?provider=notion&authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://callback?provider=google&authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://callback?provider=chatgpt&provider=notion&authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://callback?provider=chatgpt",
        "MuscleMemory.KimchiLabs.com://callback?provider=chatgpt&authorization_id=",
        "MuscleMemory.KimchiLabs.com://callback?provider=chatgpt&authorization_id=abc&authorization_id=def",
        "MuscleMemory.KimchiLabs.com://oauth/other?authorization_id=abc",
        "MuscleMemory.KimchiLabs.com://oauth/chatgpt",
        "MuscleMemory.KimchiLabs.com://oauth/chatgpt?authorization_id=",
        "MuscleMemory.KimchiLabs.com://oauth/chatgpt?authorization_id=abc&authorization_id=def",
        "MuscleMemory.KimchiLabs.com://oauth/chatgpt?authorization_id=a%2Fb"
    ])
    func ignoresInvalidRoutes(_ link: String) throws {
        let url = try #require(URL(string: link))
        #expect(ChatGPTConnectionRoute(url: url) == nil)
    }
}
