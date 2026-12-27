import Foundation
import SQLite3

public enum Value: Equatable, Sendable {
  case int(Int)
  case text(String)
  case null
  init(_ n: Int?) { self = n.map(Value.int) ?? .null }
}

public typealias DbRow = [String: Value]

/// What the store needs from a database.
public protocol Db: AnyObject {
  func exec(_ sql: String) throws
  @discardableResult func run(_ sql: String, _ params: [Value]) throws -> Int
  func rows(_ sql: String, _ params: [Value]) throws -> [DbRow]
  /// All or nothing.
  func transaction(_ work: () throws -> Void) throws
}

public struct DbError: Error, CustomStringConvertible {
  public let description: String
  public init(_ description: String) { self.description = description }
}

/// The phone's own SQLite.
public final class SQLiteDb: Db {
  private var db: OpaquePointer?

  /// `:memory:` for tests.
  public init(path: String) throws {
    guard sqlite3_open(path, &db) == SQLITE_OK else {
      let message = failure()
      sqlite3_close(db)
      throw message
    }
    sqlite3_busy_timeout(db, 2000)
  }
  deinit { sqlite3_close(db) }

  private func failure() -> DbError { DbError(String(cString: sqlite3_errmsg(db))) }

  public func exec(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
  }

  public func run(_ sql: String, _ params: [Value]) throws -> Int {
    _ = try rows(sql, params)
    return Int(sqlite3_last_insert_rowid(db))
  }

  public func rows(_ sql: String, _ params: [Value]) throws -> [DbRow] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
    defer { sqlite3_finalize(statement) }
    let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for (i, param) in params.enumerated() {
      let at = Int32(i + 1)
      let bound =
        switch param {
        case .int(let n): sqlite3_bind_int64(statement, at, Int64(n))
        case .text(let s): sqlite3_bind_text(statement, at, s, -1, copy)
        case .null: sqlite3_bind_null(statement, at)
        }
      guard bound == SQLITE_OK else { throw failure() }
    }
    var found: [DbRow] = []
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_ROW:
        var row: DbRow = [:]
        for c in 0..<sqlite3_column_count(statement) {
          row[String(cString: sqlite3_column_name(statement, c))] =
            switch sqlite3_column_type(statement, c) {
            case SQLITE_NULL: .null
            case SQLITE_TEXT: .text(String(cString: sqlite3_column_text(statement, c)))
            default: .int(Int(sqlite3_column_int64(statement, c)))
            }
        }
        found.append(row)
      case SQLITE_DONE: return found
      default: throw failure()
      }
    }
  }

  public func transaction(_ work: () throws -> Void) throws {
    try exec("BEGIN IMMEDIATE")
    do {
      try work()
      try exec("COMMIT")
    } catch {
      try? exec("ROLLBACK")
      throw error
    }
  }
}
