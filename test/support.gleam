//// Helpers shared by the test modules.

import gleam/bit_array
import gleam/dynamic.{type Dynamic}

@external(erlang, "file", "read_file")
fn read_file(path: String) -> Result(BitArray, Dynamic)

/// Reads a file from the project directory, for the tests that run the parser
/// over the real example source.
pub fn read_file_or_panic(path: String) -> String {
  case read_file(path) {
    Ok(bytes) ->
      case bit_array.to_string(bytes) {
        Ok(text) -> text
        Error(_) -> panic as "the file is not valid UTF-8"
      }
    Error(_) -> panic as "the file could not be read"
  }
}
