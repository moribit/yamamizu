const std = @import("std");
const ak = @import("akamata");
const feed = @import("feed.zig");
const render = @import("render.zig");
pub const std_options: std.Options = .{ .logFn = struct {
    fn log(comptime _: std.log.Level, comptime _: @TypeOf(.enum_literal), comptime _: []const u8, _: anytype) void {}
}.log };
const State = struct {};
const Context = ak.Context(State);
fn handler(comptime index: usize) fn (*Context) anyerror!void {
    return struct {
        fn call(c: *Context) anyerror!void {
            if (index == 12) c.status(404);
            try c.header("x-content-type-options", "nosniff");
            try seedPage(c, index, 1, false);
        }
    }.call;
}
fn seedPage(c: *Context, index: usize, page_number: usize, english: bool) anyerror!void {
    const data = @import("content");
    const seed = try std.json.parseFromSlice([]feed.Article, c.arena, data.initial, .{ .ignore_unknown_fields = true });
    const excluded = try std.json.parseFromSlice([][]const u8, c.arena, data.exclusions, .{});
    var articles: std.ArrayList(feed.Article) = .empty;
    for (seed.value) |article| {
        var skip = false;
        for (excluded.value) |value| if (std.mem.eql(u8, value, article.id) or std.mem.eql(u8, value, article.source_url)) {
            skip = true;
            break;
        };
        if (!skip) try articles.append(c.arena, article);
    }
    if (page_number < 1 or page_number > @max(1, (articles.items.len + 9) / 10)) {
        c.status(404);
        try c.html(try render.page(c.arena, 12, &.{}, null, 1));
        return;
    }
    try c.html(if (english) try render.englishPage(c.arena, index, articles.items, null, page_number) else try render.page(c.arena, index, articles.items, null, page_number));
}
fn journalPage(c: *Context, number: ak.Path(usize, "number")) anyerror!void {
    try seedPage(c, 8, number.value, false);
}
fn route(comptime path: []const u8, comptime index: usize) @TypeOf(ak.endpoint(.{ .method = .GET, .path = path, .handler = handler(index), .fallback = .internal_server_error })) {
    return ak.endpoint(.{ .method = .GET, .path = path, .handler = handler(index), .fallback = .internal_server_error });
}
fn englishHandler(comptime index: usize) fn (*Context) anyerror!void {
    return struct {
        fn call(c: *Context) anyerror!void {
            try seedPage(c, index, 1, true);
        }
    }.call;
}
fn enRoute(comptime path: []const u8, comptime index: usize) @TypeOf(ak.endpoint(.{ .method = .GET, .path = path, .handler = englishHandler(index), .fallback = .internal_server_error })) {
    return ak.endpoint(.{ .method = .GET, .path = path, .handler = englishHandler(index), .fallback = .internal_server_error });
}
fn englishJournal(c: *Context, number: ak.Path(usize, "number")) anyerror!void {
    try seedPage(c, 8, number.value, true);
}
const App = ak.App(.{ .State = State, .routes = .{
    route("/", 0),                                                                                                                       route("/about", 1),                    route("/visit", 2),
    route("/exhibitions", 3),                                                                                                            route("/exhibitions/nature", 4),       route("/exhibitions/history", 5),
    route("/exhibitions/animals", 6),                                                                                                    route("/facilities", 7),               route("/journal", 8),
    route("/access", 9),                                                                                                                 route("/about-this-site", 10),         enRoute("/en/", 0),
    enRoute("/en/about", 1),                                                                                                             enRoute("/en/visit", 2),               enRoute("/en/exhibitions", 3),
    enRoute("/en/exhibitions/nature", 4),                                                                                                enRoute("/en/exhibitions/history", 5), enRoute("/en/exhibitions/animals", 6),
    enRoute("/en/facilities", 7),                                                                                                        enRoute("/en/journal", 8),             enRoute("/en/access", 9),
    enRoute("/en/about-this-site", 10),                                                                                                  route("/404", 12),                     ak.endpoint(.{ .method = .GET, .path = "/journal/page/:number", .handler = journalPage, .fallback = .internal_server_error }),
    ak.endpoint(.{ .method = .GET, .path = "/en/journal/page/:number", .handler = englishJournal, .fallback = .internal_server_error }),
} });
var app: App = undefined;
var initialized = false;
export fn akamata_init() i32 {
    if (initialized) return 0;
    app = App.init(std.heap.wasm_allocator) catch return -1;
    app.serve(.{ .parse_limits = .{ .max_body_bytes = 0 } }) catch return -1;
    initialized = true;
    return 0;
}
// Fresh WASM instance per sync. Fixed arena prevents untrusted XML or JSON
// from consuming the isolate's memory. No asynchronous host imports required.
var arena_storage: [16 * 1024 * 1024]u8 = undefined;
var output: []const u8 = "";
var sync_error: []const u8 = "";
const SyncInput = struct { xml: []const u8, previous: []const feed.Article = &.{}, excluded: []const []const u8 = &.{}, synced_at: []const u8, previous_fingerprint: ?[]const u8 = null, mode: feed.PublicationMode = .link_only };
const Page = struct { path: []const u8, html: []const u8 };
fn synchronize(a: std.mem.Allocator, bytes: []const u8) ![]const u8 {
    const parsed = try std.json.parseFromSlice(SyncInput, a, bytes, .{ .allocate = .alloc_always });
    const input = parsed.value;
    if (input.mode != .link_only) return error.FullContentNotAuthorized;
    _ = try feed.timestamp(input.synced_at);
    if (input.previous.len > 60 or input.excluded.len > 200) return error.InvalidInput;
    const fresh = try feed.parse(a, input.xml);
    const articles = try feed.merge(a, fresh, input.previous, input.excluded);
    const article_json = try std.json.Stringify.valueAlloc(a, articles, .{});
    const data = @import("content");
    const revision = try std.fmt.allocPrint(a, "{s}{s}{s}{s}{s}{s}{s}{s}{s}{s}{s}{s}{s}", .{ article_json, @embedFile("render.zig"), data.museum, data.exhibitions, data.facilities, data.site, data.sources, @import("assets").css, @import("assets").landscape, @import("assets").photo, @import("assets").photo_small, data.translations, @embedFile("localize.zig") });
    const fingerprint = try feed.hash(a, revision);
    if (input.previous_fingerprint) |previous| if (std.mem.eql(u8, previous, fingerprint)) return std.json.Stringify.valueAlloc(a, .{ .articles = articles, .pages = @as([]const Page, &.{}), .fingerprint = fingerprint }, .{});
    var pages: std.ArrayList(Page) = .empty;
    try pages.append(a, .{ .path = "/", .html = try render.page(a, 0, articles, input.synced_at, 1) });
    try pages.append(a, .{ .path = "/en/", .html = try render.englishPage(a, 0, articles, input.synced_at, 1) });
    const count = @max(1, (articles.len + 9) / 10);
    for (1..count + 1) |n| try pages.append(a, .{ .path = if (n == 1) "/journal" else try std.fmt.allocPrint(a, "/journal/page/{d}", .{n}), .html = try render.page(a, 8, articles, input.synced_at, n) });
    for (1..count + 1) |n| try pages.append(a, .{ .path = if (n == 1) "/en/journal" else try std.fmt.allocPrint(a, "/en/journal/page/{d}", .{n}), .html = try render.englishPage(a, 8, articles, input.synced_at, n) });
    return std.json.Stringify.valueAlloc(a, .{ .articles = articles, .pages = pages.items, .fingerprint = fingerprint }, .{});
}
export fn sync_feed(ptr: usize, len: usize) i32 {
    output = "";
    sync_error = "";
    if (ptr == 0 or len > 2 * 1024 * 1024) {
        sync_error = "InputTooLarge";
        return -1;
    }
    var fixed = std.heap.FixedBufferAllocator.init(&arena_storage);
    const bytes: [*]const u8 = @ptrFromInt(ptr);
    output = synchronize(fixed.allocator(), bytes[0..len]) catch |err| {
        sync_error = @errorName(err);
        return -1;
    };
    return 0;
}
export fn sync_output_ptr() usize {
    return @intFromPtr(output.ptr);
}
export fn sync_output_len() usize {
    return output.len;
}
export fn sync_error_ptr() usize {
    return @intFromPtr(sync_error.ptr);
}
export fn sync_error_len() usize {
    return sync_error.len;
}
