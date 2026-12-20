// Localizes only trusted, generated UI text using reviewed JSON translations.
// The official journal subtree is copied verbatim, never translated.
const std = @import("std");
const feed = @import("feed.zig");
const data = @import("content");
const A = std.mem.Allocator;
const Pair = struct { ja: []const u8, en: []const u8 };
const english_titles = [_][]const u8{ "Higashi Village museum guide", "About the museum", "Plan your visit", "Exhibitions", "Nature of Yanbaru", "History and daily life", "Animals at the museum", "Facilities", "Museum journal", "Access", "About this website", "Museum guide", "Page not found" };
fn replace(a: A, s: []const u8, old: []const u8, new: []const u8) ![]const u8 {
    return std.mem.replaceOwned(u8, a, s, old, new);
}
pub fn english(a: A, html: []const u8, index: usize, ja_path: []const u8, page_number: usize) ![]const u8 {
    const pairs = (try std.json.parseFromSlice([]Pair, a, data.translations, .{})).value;
    const site = (try std.json.parseFromSlice(struct { origin: []const u8 }, a, data.site, .{ .ignore_unknown_fields = true })).value;
    const en_path = if (std.mem.eql(u8, ja_path, "/")) "/en/" else try std.fmt.allocPrint(a, "/en{s}", .{ja_path});
    const title = if (index == 8 and page_number > 1) try std.fmt.allocPrint(a, "Museum journal — page {d}", .{page_number}) else english_titles[index];
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < html.len) {
        if (std.mem.startsWith(u8, html[i..], "<ol class=\"journal-list\">")) {
            const end = (std.mem.indexOfPos(u8, html, i, "</ol>") orelse return error.InvalidGeneratedHtml) + 5;
            try out.appendSlice(a, "<ol class=\"journal-list\" lang=\"ja\">");
            try out.appendSlice(a, html[i + "<ol class=\"journal-list\">".len .. end]);
            i = end;
            continue;
        }
        if (std.mem.startsWith(u8, html[i..], "<title>")) {
            const end = (std.mem.indexOfPos(u8, html, i, "</title>") orelse return error.InvalidGeneratedHtml) + 8;
            try out.appendSlice(a, try std.fmt.allocPrint(a, "<title>{s} | Yamamizu unofficial guide</title>", .{try feed.escape(a, title)}));
            i = end;
            continue;
        }
        if (html[i] == '<') {
            const end = (std.mem.indexOfScalarPos(u8, html, i, '>') orelse return error.InvalidGeneratedHtml) + 1;
            const raw = html[i..end];
            var tag = raw;
            if (std.mem.startsWith(u8, raw, "<a class=\"language\"")) {
                const closing = (std.mem.indexOfPos(u8, html, end, "</a>") orelse return error.InvalidGeneratedHtml) + 4;
                try out.appendSlice(a, try std.fmt.allocPrint(a, "<a class=\"language\" href=\"{s}?lang=ja\" lang=\"ja\" hreflang=\"ja\">日本語</a>", .{ja_path}));
                i = closing;
                continue;
            }
            if (std.mem.indexOf(u8, tag, "lang=\"ja\"") != null) tag = try replace(a, tag, "lang=\"ja\"", "lang=\"en\"");
            if (std.mem.startsWith(u8, tag, "<a ")) {
                if (std.mem.indexOf(u8, tag, "href=\"/")) |pos| {
                    const start = pos + 6;
                    const stop = std.mem.indexOfScalarPos(u8, tag, start, '"') orelse return error.InvalidGeneratedHtml;
                    const old = tag[start..stop];
                    const url = if (std.mem.eql(u8, old, "/")) "/en/" else try std.fmt.allocPrint(a, "/en{s}", .{old});
                    tag = try std.fmt.allocPrint(a, "{s}{s}{s}", .{ tag[0..start], url, tag[stop..] });
                }
                tag = try replace(a, tag, "tel:0980-51-2828", "tel:+81980512828");
            }
            if (std.mem.indexOf(u8, tag, "rel=\"canonical\"") != null or std.mem.indexOf(u8, tag, "property=\"og:url\"") != null) {
                tag = try replace(a, tag, try std.fmt.allocPrint(a, "{s}{s}", .{ site.origin, ja_path }), try std.fmt.allocPrint(a, "{s}{s}", .{ site.origin, en_path }));
            }
            if (std.mem.indexOf(u8, tag, "property=\"og:title\"") != null) tag = try std.fmt.allocPrint(a, "<meta property=\"og:title\" content=\"{s} | Unofficial guide\">", .{try feed.escape(a, title)});
            if (std.mem.indexOf(u8, tag, "property=\"og:locale\"") != null) tag = "<meta property=\"og:locale\" content=\"en_US\">";
            var non_ascii = false;
            for (tag) |c| if (c >= 128) {
                non_ascii = true;
                break;
            };
            if (non_ascii) for (pairs) |pair| {
                if (std.mem.indexOf(u8, tag, pair.ja) != null) tag = try replace(a, tag, pair.ja, try feed.escape(a, pair.en));
            };
            try out.appendSlice(a, tag);
            i = end;
        } else {
            const end = std.mem.indexOfScalarPos(u8, html, i, '<') orelse html.len;
            const raw = html[i..end];
            const text = std.mem.trim(u8, raw, " \r\n\t");
            var translated = false;
            for (pairs) |pair| if (std.mem.eql(u8, text, pair.ja)) {
                try out.appendSlice(a, try feed.escape(a, pair.en));
                translated = true;
                break;
            };
            if (!translated) try out.appendSlice(a, raw);
            i = end;
        }
    }
    return out.toOwnedSlice(a);
}
