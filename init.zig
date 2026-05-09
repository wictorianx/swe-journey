const std = @import("std");
const WINDOW_SIZE: usize = 4096;
const LOOKAHEAD_SIZE: usize = 15;
const MIN_MATCH: usize = 3;
// The data payload for a match
const MatchData = struct {
    distance: usize,
    length: usize,
};

// The tagged union holding either a raw byte or a match
const Token = union(enum) {
    literal: u8,
    match: MatchData,
};

const BitWriter = struct {
    // 1. A pointer to the output list
    out_list: *std.ArrayList(u8),
    // 2. The staging area for bits (starts empty at 0)
    working_byte: u8 = 0,
    // 3. The counter for how many bits are in the staging area (starts at 0)
    bit_count: u8 = 0,
    pub fn init(list_pointer: *std.ArrayList(u8)) BitWriter {
        return BitWriter{
            .out_list = list_pointer,
            // working_byte and bit_count default to 0 automatically based on the struct definition
        };
    }
    //const extracted_bit = (my_byte >> @intCast(u3, position)) & 1;
    pub fn writeBit(self: *BitWriter, bit: u1) !void {
        const bit_8 = @as(u8, bit);
        const shift_amount = 7 - self.bit_count;
        self.working_byte |= (bit_8 << @intCast(shift_amount));
        self.bit_count += 1;

        // Appending
        if (self.bit_count == 8) {
            try self.out_list.append(self.working_byte);
            self.working_byte = 0;
            self.bit_count = 0;
        }
    }
    pub fn flush(self: *BitWriter) !void {
        if (self.bit_count > 0) {
            try self.out_list.append(self.working_byte);
            self.working_byte = 0;
            self.bit_count = 0;
        }
    }
    pub fn writeByte(self: *BitWriter, byte: u8) !void {
        var i: u3 = 7;
        var bit: u8 = 0;
        while (true) {
            bit = byte >> i & 1;
            try self.writeBit(@as(u1, @intCast(bit)));
            if (i == 0) {
                break;
            }
            i -= 1;
        }
    }
};
pub fn findLongestMatch(search_window: []const u8, lookahead: []const u8) MatchData {
    var best_length: usize = 0;
    var best_distance: usize = 0;
    var search_idx: usize = 0;

    // Outer loop: try every starting position in the search window
    while (search_idx < search_window.len) : (search_idx += 1) {
        var match_len: usize = 0;

        // Inner loop: safely count matching bytes without overflowing bounds
        while (search_idx + match_len < search_window.len and
            match_len < lookahead.len and
            search_window[search_idx + match_len] == lookahead[match_len])
        {
            match_len += 1;
        }

        if (match_len > best_length) {
            best_length = match_len;
            best_distance = search_window.len - search_idx;
        }
    }
    return MatchData{ .distance = best_distance, .length = best_length };
}

pub fn compress(allocator: std.mem.Allocator, input: []const u8 )!std.ArrayList(u8){
    var out_list = std.ArrayList(u8).init(allocator);
var writer = BitWriter.init(&out_list);
    var current_pos: usize = 0;
    while (current_pos < input.len){
       const window_start = if (current_pos >= WINDOW_SIZE) current_pos - WINDOW_SIZE else 0;
        const search_window = input[window_start..current_pos];
        const lookahead_end = @min(current_pos + LOOKAHEAD_SIZE,input.len);
        const lookahead = input[current_pos..lookahead_end];

    // 3. Call your matcher
        const match = findLongestMatch(search_window, lookahead);
        if (match.length >= MIN_MATCH) {
        try writer.writeBit(0);
        const dist_16 = @as(u16, @intCast(match.distance));
        const len_16 = @as(u16, @intCast(match.length));
        const packed_token = (dist_16 << 4) | len_16;
        const high_byte = @as(u8, @intCast(packed_token >> 8));
        const low_byte = @as(u8, @intCast(packed_token & 0xFF));
        try writer.writeByte(high_byte);
try writer.writeByte(low_byte);
        current_pos += match.length; // Jump forward by the match size
    } else {
        try writer.writeBit(1);
        try writer.writeByte(input[current_pos]);
        
        current_pos += 1; // Move forward by 1 byte
    }
    
    }
    try writer.flush();
    return out_list;

}