import Foundation
import SwaypadModel

// The `swaypad` command. It reads what the app has saved and leaves proposals for it. It cannot
// change a layout, press a key, send a message or answer a permission request.

let help = """
swaypad: read what Swaypad knows about coding agents, and propose trackpad layouts.

Swaypad is a Mac menu bar app. While its key is held the trackpad becomes five areas
(centre, left, right, top and bottom edges), and each slide or click runs one action.

COMMANDS
  swaypad status                 Agent sessions as JSON, those waiting for the user first.
  swaypad layout list            The layouts in use: id, name, mode and apps.
  swaypad layout list <id>       One layout in full, as a document you can edit and propose.
  swaypad layout schema          The JSON Schema of a layout document.
  swaypad layout check <file|->  Check a document. Changes nothing.
  swaypad layout propose <file|->
                                 Check a document and leave it for the user to accept in Swaypad.
  swaypad --help

The tool is inside the app, at Swaypad.app/Contents/Helpers/swaypad.
Use - to read a document from standard input. All output is JSON, except this help and errors
in how the command was typed. Exit status: 0 done, 1 the document was refused, 2 wrong usage.

PROPOSING A LAYOUT
  1. swaypad layout list                       pick the closest layout
  2. swaypad layout list safari > mine.json    start from it
  3. edit mine.json: change "id" and "name", set "bundleIDs" to the apps it is for
  4. swaypad layout check mine.json
  5. swaypad layout propose mine.json
Nothing applies until the user accepts it in Swaypad. Accepting never overwrites a layout: it
adds a new one, which takes over the apps it names. Every command, link, app, snippet, shortcut
and menu command in a proposal is shown to the user first. A saved shell command, and a snippet
with a line break in it, always need a click to run. A layout file saved as Name.swaypad is the
same document, and opening it shows the same review.

THE RING
  A document may carry "ring" beside "profiles": the eight slots shown while Command is held too,
  clockwise from the top, with null for an empty one. Accepting it replaces the user's ring, so
  leave it out unless the ring is what they asked for.
    "ring":{"slots":[{"label":"Calendar","symbol":"calendar","commit":"release",
      "action":{"openApp":{"bundleID":"com.apple.iCal","name":"Calendar"}}},null,null,null,null,null,null,null]}
  With only a ring, "profiles" is []. Prompt, file and effort choosers can't go on it.

A SMALL DOCUMENT
  {"format":"swaypad.profiles","version":1,"profiles":[{
    "id":"notes","name":"Notes","mode":"custom","bundleIDs":["com.apple.Notes"],
    "sensitivity":1,"isBuiltIn":false,
    "centre":{"horizontal":{"pair":{"positive":{"label":"New note","symbol":"square.and.pencil",
      "action":{"menu":{"path":["File","New Note"]}},"commit":"release"}}}},
    "edges":{"right":{"continuous":{"_0":"volume"}}}
  }]}

RULES WORTH KNOWING
  "openApp" opens or brings forward an app. "text" types a snippet of at most 2,000 characters
  at the insertion point, without using the clipboard. It is refused while secure input is on.
  "free": true on "centre" lets one slide use both axes, when all four directions are "step".
  commit "release" runs when the key is let go, "confirm" also needs a click, and "step" repeats
  as the finger slides (for edges, a free centre, and actions that are safe to repeat).
  Use "confirm" for anything that closes, deletes, sends or publishes.
  No layout can approve, deny or answer an agent's permission request.
"""

let schema = """
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "title": "Swaypad layout document",
  "type": "object",
  "required": ["format", "version", "profiles"],
  "properties": {
    "format": {"const": "swaypad.profiles"},
    "version": {"const": 1},
    "profiles": {"type": "array", "maxItems": 200, "items": {"$ref": "#/$defs/profile"}, "description": "May be empty only when there is a ring."},
    "ring": {"$ref": "#/$defs/ring"}
  },
  "$defs": {
    "profile": {
      "type": "object",
      "required": ["id", "name", "mode", "bundleIDs", "centre", "edges", "sensitivity", "isBuiltIn"],
      "properties": {
        "id": {"type": "string", "maxLength": 100},
        "name": {"type": "string", "maxLength": 80},
        "mode": {"enum": ["system", "browser", "code", "creative", "meeting", "agents", "custom"]},
        "bundleIDs": {"type": "array", "maxItems": 20, "items": {"type": "string"}, "description": "Apps it is for. Empty with mode system: every app without its own layout."},
        "centre": {"type": "object", "properties": {"vertical": {"$ref": "#/$defs/axis"}, "horizontal": {"$ref": "#/$defs/axis"}, "free": {"type": "boolean", "description": "One slide can use both axes. Needs step on every direction."}}},
        "edges": {"type": "object", "properties": {"left": {"$ref": "#/$defs/axis"}, "right": {"$ref": "#/$defs/axis"}, "top": {"$ref": "#/$defs/axis"}, "bottom": {"$ref": "#/$defs/axis"}}, "description": "Up is positive on left and right, right is positive on top and bottom."},
        "click": {"$ref": "#/$defs/control", "description": "A click while the key is held."},
        "sensitivity": {"type": "number", "minimum": 0.25, "maximum": 4},
        "isBuiltIn": {"type": "boolean", "description": "Always false in what you write."}
      }
    },
    "ring": {
      "type": "object",
      "required": ["slots"],
      "properties": {"slots": {"type": "array", "maxItems": 8, "items": {"oneOf": [{"type": "null"}, {"$ref": "#/$defs/control"}]}, "description": "Clockwise from the top."}}
    },
    "axis": {
      "oneOf": [
        {"type": "object", "required": ["continuous"], "properties": {"continuous": {"type": "object", "required": ["_0"], "properties": {"_0": {"enum": ["volume", "brightness"]}}}}},
        {"type": "object", "required": ["pair"], "properties": {"pair": {"type": "object", "properties": {"negative": {"$ref": "#/$defs/control", "description": "Left or down."}, "positive": {"$ref": "#/$defs/control", "description": "Right or up."}}}}}
      ]
    },
    "control": {
      "type": "object",
      "required": ["label", "symbol", "action", "commit"],
      "properties": {
        "label": {"type": "string", "maxLength": 60},
        "symbol": {"type": "string", "description": "An SF Symbol name."},
        "action": {"$ref": "#/$defs/action"},
        "commit": {"enum": ["step", "release", "confirm"]}
      }
    },
    "action": {
      "type": "object",
      "minProperties": 1,
      "maxProperties": 1,
      "additionalProperties": false,
      "properties": {
        "keystroke": {"type": "object", "required": ["_0"], "properties": {"_0": {"$ref": "#/$defs/keystroke"}}},
        "menu": {"type": "object", "required": ["path"], "properties": {"path": {"type": "array", "minItems": 2, "maxItems": 6, "items": {"type": "string"}, "description": "Menu titles from the menu bar down. Never the Apple menu."}}},
        "media": {"type": "object", "required": ["_0"], "properties": {"_0": {"enum": ["playPause", "next", "previous"]}}},
        "window": {"type": "object", "required": ["_0"], "properties": {"_0": {"enum": ["left", "right", "maximize", "center"]}}},
        "screenshot": {"type": "object"},
        "microphone": {"type": "object", "description": "Mutes or unmutes the default microphone."},
        "shortcut": {"type": "object", "required": ["name"], "properties": {"name": {"type": "string"}}, "description": "Runs a shortcut from the Shortcuts app."},
        "sendSelection": {"type": "object", "required": ["shortcut"], "properties": {"shortcut": {"type": "string"}}},
        "shell": {"type": "object", "required": ["name", "command"], "properties": {"name": {"type": "string"}, "command": {"type": "string", "maxLength": 4000}, "directory": {"type": "string"}}},
        "openURL": {"type": "object", "required": ["_0"], "properties": {"_0": {"type": "string"}}},
        "openApp": {"type": "object", "required": ["bundleID", "name"], "properties": {"bundleID": {"type": "string", "maxLength": 200}, "name": {"type": "string", "maxLength": 200}}},
        "text": {"type": "object", "required": ["_0"], "properties": {"_0": {"type": "string", "maxLength": 2000, "description": "Typed where the insertion point is. Line breaks and tabs, no other control or invisible characters."}}},
        "agent": {"type": "object", "required": ["_0"], "properties": {"_0": {"enum": [\(AgentAction.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ", "))]}}},
        "sequence": {"type": "object", "required": ["_0"], "properties": {"_0": {"type": "array", "maxItems": 10, "items": {"$ref": "#/$defs/action"}}}}
      }
    },
    "keystroke": {
      "type": "object",
      "required": ["display", "keyCode", "command", "shift", "option", "control"],
      "properties": {
        "display": {"type": "string", "maxLength": 40, "description": "Such as ⇧⌘T."},
        "keyCode": {"type": "integer", "minimum": 0, "maximum": 127, "description": "Virtual key code on a US keyboard."},
        "command": {"type": "boolean"}, "shift": {"type": "boolean"}, "option": {"type": "boolean"}, "control": {"type": "boolean"}
      }
    }
  }
}
"""

// HOME first, so a test can point somewhere else.
let home = ProcessInfo.processInfo.environment["HOME"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser
let paths = EnginePaths(home: home, helper: home)

func emit(_ value: some Encodable) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    if let data = try? encoder.encode(value) { print(String(decoding: data, as: UTF8.self)) }
}

func usage() -> Never {
    FileHandle.standardError.write(Data("swaypad: that isn’t a command. Run swaypad --help.\n".utf8))
    exit(2)
}

// MARK: status

struct Status: Encodable {
    struct Session: Encodable {
        var id, kind, name, project, directory, status, summary, source: String
        var needsYou: Bool
        var updatedAt: Date
    }
    var sessions: [Session]
    /// When Swaypad last saved what it knows. nil if it never has.
    var asOf: Date?
}

func status() {
    struct Saved: Decodable {
        var session: AgentSession?
        enum Key: CodingKey { case session }
        init(from decoder: Decoder) throws {
            session = try? decoder.container(keyedBy: Key.self).decode(AgentSession.self, forKey: .session)
        }
    }
    let saved = (try? Data(contentsOf: paths.sessions)).flatMap { try? JSONDecoder().decode([String: Saved].self, from: $0) }
    let sessions = AgentSession.ordered(saved?.values.compactMap(\.session) ?? []).map {
        Status.Session(id: $0.id, kind: $0.kind.rawValue, name: $0.kind.name, project: $0.project, directory: $0.directory,
                       status: $0.status.rawValue, summary: $0.summary, source: $0.source, needsYou: $0.status.needsAttention, updatedAt: $0.updatedAt)
    }
    let written = (try? FileManager.default.attributesOfItem(atPath: paths.sessions.path))?[.modificationDate] as? Date
    emit(Status(sessions: sessions, asOf: written))
}

// MARK: layout

func document(_ argument: String) -> Data {
    let limit = ProfileStore.maxFileSize + 1
    var data = Data()
    let handle = argument == "-" ? FileHandle.standardInput : FileHandle(forReadingAtPath: argument)
    guard let handle else { refuse("That file can’t be read.") }
    while data.count < limit, let chunk = try? handle.read(upToCount: limit - data.count), !chunk.isEmpty { data.append(chunk) }
    return data
}

struct Checked: Encodable {
    var ok = true
    var profiles: [String]
    /// Whether accepting would replace the user's ring.
    var replacesRing = false
    /// What it would run or open, which the user is shown.
    var runs: [String]
    var proposal: String?
    var message: String?
}

struct Refused: Encodable {
    var ok = false
    var error: String
}

func refuse(_ reason: String) -> Never {
    emit(Refused(error: reason))
    exit(1)
}

func list(_ id: String?) {
    let store = ProfileStore(url: paths.profiles, readOnly: true)
    if let id {
        guard let data = try? store.export([id]), store.profiles.contains(where: { $0.id == id }) else { refuse("No layout has that id.") }
        return print(String(decoding: data, as: UTF8.self))
    }
    struct Row: Encodable { var id, name, mode: String; var bundleIDs: [String]; var isBuiltIn: Bool }
    emit(store.profiles.map { Row(id: $0.id, name: $0.name, mode: $0.mode.rawValue, bundleIDs: $0.bundleIDs, isBuiltIn: $0.isBuiltIn) })
}

func check(_ argument: String, propose: Bool) {
    let data = document(argument)
    do {
        let profiles: [Profile]
        let ring: Ring?
        var id: String?
        if propose {
            let proposal = try ProposalStore(paths: paths).add(data)
            (profiles, ring, id) = (proposal.profiles, proposal.ring, proposal.id)
        } else {
            let found = try ProfileStore(url: paths.profiles, readOnly: true).validateShared(data)
            (profiles, ring) = (found.profiles, found.ring)
        }
        emit(Checked(profiles: profiles.map(\.name), replacesRing: ring?.slots.contains { $0 != nil } == true,
                     runs: ProfileProposal.runs(in: profiles, ring: ring), proposal: id,
                     message: id == nil ? nil : "Waiting for the user to accept it in Swaypad. Nothing has changed."))
    } catch {
        refuse(error.localizedDescription)
    }
}

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments.isEmpty || ["--help", "-h", "help"].contains(arguments.first) { print(help); exit(0) }
if arguments.contains(where: { $0 == "--help" || $0 == "-h" }) { print(help); exit(0) }
switch (arguments.removeFirst(), arguments.first, arguments.count) {
case ("status", nil, 0): status()
case ("layout", "schema", 1): print(schema)
case ("layout", "list", 1): list(nil)
case ("layout", "list", 2): list(arguments[1])
case ("layout", "check", 2): check(arguments[1], propose: false)
case ("layout", "propose", 2): check(arguments[1], propose: true)
default: usage()
}
exit(0)
