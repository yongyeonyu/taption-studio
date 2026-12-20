// Local contract probe. The Node harness supplies an ephemeral loopback port.
// The SDK sees its original HTTPS endpoint. No traffic leaves the test machine.
import Foundation
import BOKKIBYOA

struct Grant: Decodable {
    let owner, token: String
    let ownerID, productID, roomID, agentID: UUID
}
struct Access: Decodable { let token: String }
struct Receipt: Decodable { let proposal: AgentProposal; let phase: String }

let port = Int(CommandLine.arguments[1])!
let connection = AgentConnection(host: "finalier.invalid")!
let client = URLSession(configuration: .ephemeral)

func transport(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let original = request.url!
    precondition(original.host == connection.host && original.scheme == "https")
    var local = request
    var parts = URLComponents(url: original, resolvingAgainstBaseURL: false)!
    parts.scheme = "http"
    parts.host = "127.0.0.1"
    parts.port = port
    local.url = parts.url
    let (data, response) = try await client.data(for: local)
    let status = (response as! HTTPURLResponse).statusCode
    return (data, HTTPURLResponse(url: original, statusCode: status, httpVersion: nil, headerFields: nil)!)
}

func call(_ method: String, _ path: String, _ token: String? = nil,
          _ body: Data? = nil, expecting status: Int = 200) async throws -> Data {
    var req = URLRequest(url: URL(string: "https://finalier.invalid/" + path)!)
    req.httpMethod = method
    req.httpBody = body
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
    let (data, response) = try await transport(req)
    precondition(response.statusCode == status)
    return data
}

for agent in ["pickle", "keyring"] {
    let tool = "shorten_selected_clip_2s"
    let tools = [tool,"decor_move","edit_subtitle"] + (1...97).map { "sample_command_\($0)" }
    let body = try JSONSerialization.data(withJSONObject: ["agent": agent, "scope": "write", "actions": tools])
    let decoder = JSONDecoder()
    let keys = try decoder.decode(Grant.self, from: await call("POST", "session", nil, body, expecting: 201))
    let scope = AgentScope(owner: keys.ownerID, product: keys.productID, room: keys.roomID, agent: keys.agentID)
    let deadline = Int(Date().timeIntervalSince1970) + 590
    let invite = try await connection.issueInvitation(scope: scope, permissions: [.read,.preview,.execute,.result],
        tools: Set(tools), exchangeBy: deadline, expires: deadline) { original in
        var request = original
        request.setValue("Bearer " + keys.owner, forHTTPHeaderField: "Authorization")
        return try await transport(request)
    }
    _ = try await call("GET", String(invite.link.path.dropFirst()))
    let code = try JSONEncoder().encode(["code": invite.link.lastPathComponent])
    let token = try decoder.decode(Access.self, from: await call("POST", "v1/exchange", nil, code)).token
    let choices = try decoder.decode([AgentProposal].self, from: await call("GET","v1/choices",token))
    precondition(choices.count == 50 && choices[0].tool == tool && choices[0].conversation == scope.room)
    let data = try await call("POST", "v1/commands", token, JSONEncoder().encode(choices[0]))
    let receipt = try decoder.decode(Receipt.self, from: data)
    precondition(receipt.phase == "pending" && receipt.proposal == choices[0])
    let feed = connection.changeRequest(token: keys.token, after: 0)!
    let (page, response) = try await transport(feed)
    let check = try AgentCheckpoint().applying(status: response.statusCode, data: page, etag: nil) { events, _ in
        precondition(events.first?.entity == "command")
    }
    precondition(check.cursor == 1)
    let result = try JSONEncoder().encode(["id":choices[0].command.uuidString.lowercased(),"status":"declined"])
    _ = try await call("POST", "result", keys.owner, result, expecting: 204)
    let args = ["action":"decor_move","id":"move","value":"25,75"]
    _ = try await call("POST","command",token,JSONEncoder().encode(args),expecting:202)
    struct Pending: Decodable { let value: String; let action: String }
    let queued = try decoder.decode(Pending.self, from: await call("GET","command",keys.owner))
    precondition(queued.value == "25,75" && queued.action == "decor_move")
    _ = try await call("DELETE", "session", keys.owner, expecting: 204)
    _ = try await call("GET", "app", token, expecting: 401)
    print(agent, "SDK invitation, proposal, change feed, rejection and revocation passed")
}
