const std = @import("std");
pub const A = std.mem.Allocator;
pub const PublicationMode = enum { link_only, full_content };
pub const Article = struct {
    id: []const u8,
    source_url: []const u8,
    title: []const u8,
    published_at: []const u8,
    updated_at: ?[]const u8 = null,
    categories: []const []const u8 = &.{},
    content_hash: []const u8,
};
pub fn hash(a: A, value: []const u8) ![]const u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(value, &digest, .{});
    return a.dupe(u8, &std.fmt.bytesToHex(digest, .lower));
}
pub fn validUrl(url: []const u8) bool {
    const prefix = "https://yamamizuh.hatenablog.com/entry/";
    if (!std.mem.startsWith(u8, url, prefix) or url.len > 512 or url.len == prefix.len) return false;
    for (url[prefix.len..]) |c| if (!(std.ascii.isAlphanumeric(c) or c == '/' or c == '_' or c == '-')) return false;
    var it = std.mem.splitScalar(u8, url[prefix.len..], '/');
    while (it.next()) |part| if (part.len == 0) return false;
    return true;
}
fn number(s: []const u8) !i64 {
    return std.fmt.parseInt(i64, s, 10) catch error.InvalidDate;
}
pub fn timestamp(s: []const u8) !i64 {
    if (s.len != 20 and s.len != 25) return error.InvalidDate;
    if (s[4] != '-' or s[7] != '-' or s[10] != 'T' or s[13] != ':' or s[16] != ':') return error.InvalidDate;
    for (s, 0..) |c, i| if (i != 4 and i != 7 and i != 10 and i != 13 and i != 16 and i < 19 and !std.ascii.isDigit(c)) return error.InvalidDate;
    const y = try number(s[0..4]);
    const m = try number(s[5..7]);
    const d = try number(s[8..10]);
    const h = try number(s[11..13]);
    const min = try number(s[14..16]);
    const sec = try number(s[17..19]);
    if (y < 1970 or y > 2100 or m < 1 or m > 12 or h > 23 or min > 59 or sec > 59) return error.InvalidDate;
    const leap = @mod(y, 4) == 0 and (@mod(y, 100) != 0 or @mod(y, 400) == 0);
    const md = [_]i64{ 31, if (leap) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (d < 1 or d > md[@intCast(m - 1)]) return error.InvalidDate;
    var days: i64 = 0;
    var year: i64 = 1970;
    while (year < y) : (year += 1) days += if (@mod(year, 4) == 0 and (@mod(year, 100) != 0 or @mod(year, 400) == 0)) @as(i64, 366) else 365;
    for (md[0..@intCast(m - 1)]) |n| days += n;
    var offset: i64 = 0;
    if (s.len == 20) {
        if (s[19] != 'Z') return error.InvalidDate;
    } else {
        if ((s[19] != '+' and s[19] != '-') or s[22] != ':') return error.InvalidDate;
        for ([_]usize{ 20, 21, 23, 24 }) |i| if (!std.ascii.isDigit(s[i])) return error.InvalidDate;
        const oh = try number(s[20..22]);
        const om = try number(s[23..25]);
        if (oh > 14 or om > 59 or (oh == 14 and om != 0)) return error.InvalidDate;
        offset = (oh * 60 + om) * 60 * @as(i64, if (s[19] == '+') 1 else -1);
    }
    return (days + d - 1) * 86400 + h * 3600 + min * 60 + sec - offset;
}
pub fn escape(a: A, s: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (s) |c| try out.appendSlice(a, switch (c) {
        '&' => "&amp;",
        '<' => "&lt;",
        '>' => "&gt;",
        '"' => "&quot;",
        '\'' => "&#39;",
        else => &.{c},
    });
    return out.toOwnedSlice(a);
}
fn decode(a: A, s: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] != '&') {
            try out.append(a, s[i]);
            i += 1;
            continue;
        }
        const end = std.mem.indexOfScalarPos(u8, s, i, ';') orelse return error.InvalidEntity;
        if (end - i > 12) return error.InvalidEntity;
        const e = s[i + 1 .. end];
        const v: u21 = if (std.mem.eql(u8, e, "amp")) '&' else if (std.mem.eql(u8, e, "lt")) '<' else if (std.mem.eql(u8, e, "gt")) '>' else if (std.mem.eql(u8, e, "quot")) '"' else if (std.mem.eql(u8, e, "apos")) '\'' else if (std.mem.startsWith(u8, e, "#x")) std.fmt.parseInt(u21, e[2..], 16) catch return error.InvalidEntity else if (std.mem.startsWith(u8, e, "#")) std.fmt.parseInt(u21, e[1..], 10) catch return error.InvalidEntity else return error.InvalidEntity;
        if (v == 0 or (v < 32 and v != 9 and v != 10 and v != 13) or v == 0xfffe or v == 0xffff) return error.InvalidEntity;
        var buf: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(v, &buf) catch return error.InvalidEntity;
        try out.appendSlice(a, buf[0..n]);
        i = end + 1;
    }
    return out.toOwnedSlice(a);
}
fn attr(a: A, raw: []const u8, key: []const u8) !?[]const u8 {
    var i: usize = 0;
    var result: ?[]const u8 = null;
    var seen: std.StringHashMap(void) = .init(a);
    defer seen.deinit();
    while (i < raw.len) {
        while (i < raw.len and std.ascii.isWhitespace(raw[i])) : (i += 1) {}
        if (i == raw.len) break;
        const start = i;
        while (i < raw.len and (std.ascii.isAlphanumeric(raw[i]) or raw[i] == ':' or raw[i] == '_' or raw[i] == '-')) : (i += 1) {}
        if (i == start) return error.InvalidXml;
        const name = raw[start..i];
        if (!validName(name)) return error.InvalidXml;
        if (seen.contains(name)) return error.InvalidXml;
        try seen.put(name, {});
        while (i < raw.len and std.ascii.isWhitespace(raw[i])) : (i += 1) {}
        if (i >= raw.len or raw[i] != '=') return error.InvalidXml;
        i += 1;
        while (i < raw.len and std.ascii.isWhitespace(raw[i])) : (i += 1) {}
        if (i >= raw.len or (raw[i] != '"' and raw[i] != '\'')) return error.InvalidXml;
        const q = raw[i];
        i += 1;
        const val = i;
        while (i < raw.len and raw[i] != q) : (i += 1) {
            if (raw[i] == '<') return error.InvalidXml;
        }
        if (i >= raw.len) return error.InvalidXml;
        const value = try decode(a, raw[val..i]);
        i += 1;
        if (std.mem.eql(u8, name, key)) result = value;
        if (i < raw.len and !std.ascii.isWhitespace(raw[i])) return error.InvalidXml;
    }
    return result;
}
const Draft = struct {
    title: []const u8 = "",
    url: []const u8 = "",
    published: []const u8 = "",
    updated: []const u8 = "",
    categories: std.ArrayList([]const u8) = .empty,
    fn finish(self: Draft, a: A) !Article {
        if (self.title.len == 0 or self.title.len > 1024 or !validUrl(self.url)) return error.InvalidArticle;
        const date = if (self.published.len > 0) self.published else self.updated;
        _ = try timestamp(date);
        if (self.updated.len > 0) _ = try timestamp(self.updated);
        const payload = try std.fmt.allocPrint(a, "{s}\n{s}\n{s}\n{s}\n", .{ self.url, self.title, date, self.updated });
        var h = std.crypto.hash.sha2.Sha256.init(.{});
        h.update(payload);
        for (self.categories.items) |c| {
            h.update(c);
            h.update("\n");
        }
        var digest: [32]u8 = undefined;
        h.final(&digest);
        return .{ .id = try hash(a, self.url), .source_url = self.url, .title = self.title, .published_at = date, .updated_at = if (self.updated.len > 0) self.updated else null, .categories = try a.dupe([]const u8, self.categories.items), .content_hash = try a.dupe(u8, &std.fmt.bytesToHex(digest, .lower)) };
    }
};
/// Strict, bounded Atom 1.0 subset. No DTD, entities beyond XML built-ins,
/// external resolution, HTML interpretation, or retained article bodies.
pub fn parse(a: A, xml: []const u8) ![]Article {
    if (xml.len > 1024 * 1024) return error.FeedTooLarge;
    if (!std.unicode.utf8ValidateSlice(xml)) return error.InvalidUtf8;
    for (xml) |c| if (c < 32 and c != 9 and c != 10 and c != 13) return error.InvalidXml;
    var stack: [32][]const u8 = undefined;
    var depth: usize = 0;
    var i: usize = 0;
    var draft: Draft = .{};
    var articles: std.ArrayList(Article) = .empty;
    var root = false;
    var closed = false;
    var text: std.ArrayList(u8) = .empty;
    while (i < xml.len) {
        if (xml[i] != '<') {
            const end = std.mem.indexOfScalarPos(u8, xml, i, '<') orelse xml.len;
            if (std.mem.indexOf(u8, xml[i..end], "]]>")) |_| return error.InvalidXml;
            const decoded = try decode(a, xml[i..end]);
            if (depth == 0 and std.mem.trim(u8, decoded, " \r\n\t").len > 0) return error.InvalidXml;
            if (depth == 3 and std.mem.eql(u8, stack[1], "entry") and metadata(stack[2])) try text.appendSlice(a, decoded);
            i = end;
            continue;
        }
        if (std.mem.startsWith(u8, xml[i..], "<!--")) {
            const e = std.mem.indexOfPos(u8, xml, i + 4, "-->") orelse return error.InvalidXml;
            if (std.mem.indexOf(u8, xml[i + 4 .. e], "--") != null) return error.InvalidXml;
            i = e + 3;
            continue;
        }
        if (std.mem.startsWith(u8, xml[i..], "<![CDATA[")) {
            if (depth == 0) return error.InvalidXml;
            const e = std.mem.indexOfPos(u8, xml, i + 9, "]]>") orelse return error.InvalidXml;
            if (depth == 3 and std.mem.eql(u8, stack[1], "entry") and metadata(stack[2])) try text.appendSlice(a, xml[i + 9 .. e]);
            i = e + 3;
            continue;
        }
        if (std.mem.startsWith(u8, xml[i..], "<!")) return error.ForbiddenDeclaration;
        if (std.mem.startsWith(u8, xml[i..], "<?")) {
            if (root or i != 0 or !std.mem.startsWith(u8, xml[i..], "<?xml ")) return error.InvalidXml;
            const e = std.mem.indexOfPos(u8, xml, i, "?>") orelse return error.InvalidXml;
            const declaration = xml[i + 6 .. e];
            if (try attr(a, declaration, "encoding")) |encoding| if (!std.ascii.eqlIgnoreCase(encoding, "utf-8")) return error.InvalidXml;
            if (!std.mem.eql(u8, (try attr(a, declaration, "version")) orelse "", "1.0")) return error.InvalidXml;
            i = e + 2;
            continue;
        }
        var end = i + 1;
        var quote: u8 = 0;
        while (end < xml.len) : (end += 1) {
            const c = xml[end];
            if (quote != 0) {
                if (c == quote) quote = 0;
            } else if (c == '"' or c == '\'') {
                quote = c;
            } else if (c == '>') break;
        }
        if (end == xml.len) return error.InvalidXml;
        var tag = std.mem.trim(u8, xml[i + 1 .. end], " \r\n\t");
        i = end + 1;
        if (tag.len == 0) return error.InvalidXml;
        const closing = tag[0] == '/';
        if (closing) tag = tag[1..];
        const selfclose = tag.len > 0 and tag[tag.len - 1] == '/';
        if (selfclose) tag = std.mem.trimEnd(u8, tag[0 .. tag.len - 1], " \r\n\t");
        const name_end = std.mem.indexOfAny(u8, tag, " \r\n\t") orelse tag.len;
        const name = tag[0..name_end];
        if (!validName(name)) return error.InvalidXml;
        if (closing) {
            if (selfclose or name_end != tag.len or depth == 0 or !std.mem.eql(u8, stack[depth - 1], name)) return error.InvalidXml;
            if (depth == 3 and std.mem.eql(u8, stack[1], "entry")) {
                const value = std.mem.trim(u8, text.items, " \r\n\t");
                if (std.mem.eql(u8, name, "title")) draft.title = try a.dupe(u8, value);
                if (std.mem.eql(u8, name, "published")) draft.published = try a.dupe(u8, value);
                if (std.mem.eql(u8, name, "updated")) draft.updated = try a.dupe(u8, value);
            }
            if (depth == 2 and std.mem.eql(u8, name, "entry")) {
                if (articles.items.len >= 100) return error.TooManyArticles;
                const article = try draft.finish(a);
                var duplicate = false;
                for (articles.items) |existing| if (std.mem.eql(u8, existing.id, article.id)) {
                    duplicate = true;
                    break;
                };
                if (!duplicate) try articles.append(a, article);
            }
            depth -= 1;
            if (depth == 0) closed = true;
            continue;
        }
        _ = try attr(a, tag[name_end..], "__validate__");
        if (depth >= 32 or closed) return error.InvalidXml;
        if (depth == 0) {
            if (root or !std.mem.eql(u8, name, "feed") or !std.mem.eql(u8, (try attr(a, tag[name_end..], "xmlns")) orelse "", "http://www.w3.org/2005/Atom")) return error.InvalidAtom;
            root = true;
        }
        if (depth == 1 and std.mem.eql(u8, name, "entry")) draft = .{};
        if (depth == 2 and std.mem.eql(u8, stack[1], "entry")) {
            text = .empty;
            if (std.mem.eql(u8, name, "link")) {
                const rel = (try attr(a, tag[name_end..], "rel")) orelse "alternate";
                if (std.mem.eql(u8, rel, "alternate")) draft.url = (try attr(a, tag[name_end..], "href")) orelse return error.InvalidArticle;
            }
            if (std.mem.eql(u8, name, "category")) {
                const term = (try attr(a, tag[name_end..], "term")) orelse "";
                if (term.len > 128 or draft.categories.items.len >= 16) return error.InvalidArticle;
                if (term.len > 0) try draft.categories.append(a, term);
            }
        }
        if (depth >= 3 and std.mem.eql(u8, stack[1], "entry") and metadata(stack[2])) return error.UnsupportedMetadata;
        stack[depth] = name;
        depth += 1;
        if (selfclose) {
            if (depth == 2 and std.mem.eql(u8, name, "entry")) return error.InvalidArticle;
            depth -= 1;
            if (depth == 0) closed = true;
        }
        if (text.items.len > 1024) return error.InvalidArticle;
    }
    if (depth != 0 or !root or !closed or articles.items.len == 0) return error.InvalidAtom;
    return articles.toOwnedSlice(a);
}
fn validName(name: []const u8) bool {
    if (name.len == 0 or !(std.ascii.isAlphabetic(name[0]) or name[0] == '_' or name[0] == ':')) return false;
    for (name[1..]) |c| if (!(std.ascii.isAlphanumeric(c) or c == '_' or c == ':' or c == '-' or c == '.')) return false;
    return true;
}
fn metadata(name: []const u8) bool {
    return std.mem.eql(u8, name, "title") or std.mem.eql(u8, name, "published") or std.mem.eql(u8, name, "updated");
}
pub fn merge(a: A, fresh: []const Article, old: []const Article, excluded: []const []const u8) ![]Article {
    var out: std.ArrayList(Article) = .empty;
    for ([_][]const Article{ fresh, old }) |items| for (items) |v| {
        if (!validUrl(v.source_url) or v.title.len == 0 or v.title.len > 1024 or v.categories.len > 16) return error.InvalidArticle;
        _ = try timestamp(v.published_at);
        if (v.updated_at) |date| _ = try timestamp(date);
        for (v.categories) |c| if (c.len > 128) return error.InvalidArticle;
        if (!std.mem.eql(u8, v.id, try hash(a, v.source_url))) return error.InvalidId;
        var skip = false;
        for (excluded) |x| if (std.mem.eql(u8, x, v.id) or std.mem.eql(u8, x, v.source_url)) {
            skip = true;
            break;
        };
        for (out.items) |x| if (std.mem.eql(u8, x.id, v.id)) {
            skip = true;
            break;
        };
        if (!skip) try out.append(a, v);
    };
    std.mem.sort(Article, out.items, {}, struct {
        fn less(_: void, x: Article, y: Article) bool {
            const tx = timestamp(x.published_at) catch 0;
            const ty = timestamp(y.published_at) catch 0;
            return if (tx == ty) std.mem.lessThan(u8, x.id, y.id) else tx > ty;
        }
    }.less);
    return a.dupe(Article, out.items[0..@min(60, out.items.len)]);
}
test "escaping, URL boundaries, calendar and timezone" {
    const a = std.testing.allocator;
    const escaped = try escape(a, "<script>&\"'");
    defer a.free(escaped);
    try std.testing.expectEqualStrings("&lt;script&gt;&amp;&quot;&#39;", escaped);
    try std.testing.expect(!validUrl("https://yamamizuh.hatenablog.com.evil/entry/x"));
    try std.testing.expect(!validUrl("https://yamamizuh.hatenablog.com/entry/../x"));
    try std.testing.expectEqual(try timestamp("2026-12-20T00:00:00Z"), try timestamp("2026-12-20T09:00:00+09:00"));
    try std.testing.expectError(error.InvalidDate, timestamp("2026-02-29T00:00:00Z"));
}
test "Atom normalizes entities and deduplicates; merge retains missing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const xml = @import("fixture").xml;
    const entries = try parse(a, xml);
    try std.testing.expectEqual(@as(usize, 2), entries.len);
    try std.testing.expectEqualStrings("森 & 川 <観察>", entries[0].title);
    const result = try merge(a, entries[1..], entries, &.{});
    try std.testing.expectEqual(@as(usize, 2), result.len);
    const removed = try merge(a, entries, entries, &.{entries[0].id});
    try std.testing.expectEqual(@as(usize, 1), removed.len);
}
test "hostile XML fails closed" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.ForbiddenDeclaration, parse(a, "<!DOCTYPE x [<!ENTITY x SYSTEM 'file:///etc/passwd'>]><feed/>"));
    try std.testing.expectError(error.InvalidUtf8, parse(a, "\xff"));
    try std.testing.expectError(error.InvalidXml, parse(a, "<feed xmlns='http://www.w3.org/2005/Atom'><entry></feed>"));
    try std.testing.expectError(error.InvalidEntity, parse(a, "<feed xmlns='http://www.w3.org/2005/Atom'>&evil;</feed>"));
    const huge = try a.alloc(u8, 1024 * 1024 + 1);
    try std.testing.expectError(error.FeedTooLarge, parse(a, huge));
    try std.testing.expectError(error.InvalidAtom, parse(a, "<feed xmlns='http://www.w3.org/2005/Atom'/>"));
}
