const std = @import("std");
pub fn build(b: *std.Build) void {
    const target = b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .freestanding });
    const options = b.addOptions();
    const Backend = enum { native, workers };
    options.addOption(Backend, "backend", .workers);
    options.addOption(bool, "with_openssl", false);
    options.addOption(bool, "runtime_cost", false);
    const ak = b.createModule(.{ .root_source_file = b.path("vendor/akamata/src/akamata.zig"), .target = target, .optimize = .ReleaseSafe });
    ak.addOptions("build_options", options);
    const assets = b.addOptions();
    var css_digest: [32]u8 = undefined;
    var svg_digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(@embedFile("public/css/site.css"), &css_digest, .{});
    std.crypto.hash.sha2.Sha256.hash(@embedFile("public/images/landscape.svg"), &svg_digest, .{});
    const css_hex = std.fmt.bytesToHex(css_digest, .lower);
    const svg_hex = std.fmt.bytesToHex(svg_digest, .lower);
    assets.addOption([]const u8, "css", b.fmt("/css/site.{s}.css", .{css_hex[0..12]}));
    assets.addOption([]const u8, "landscape", b.fmt("/images/landscape.{s}.svg", .{svg_hex[0..12]}));
    var photo_digest: [32]u8 = undefined;
    var small_digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(@embedFile("public/images/museum.webp"), &photo_digest, .{});
    std.crypto.hash.sha2.Sha256.hash(@embedFile("public/images/museum-small.webp"), &small_digest, .{});
    const photo_hex = std.fmt.bytesToHex(photo_digest, .lower);
    const small_hex = std.fmt.bytesToHex(small_digest, .lower);
    assets.addOption([]const u8, "photo", b.fmt("/images/museum.{s}.webp", .{photo_hex[0..12]}));
    assets.addOption([]const u8, "photo_small", b.fmt("/images/museum-small.{s}.webp", .{small_hex[0..12]}));
    const content = b.createModule(.{ .root_source_file = b.path("content/data.zig") });
    const exe = b.addExecutable(.{ .name = "yamamizu", .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
        .imports = &.{ .{ .name = "akamata", .module = ak }, .{ .name = "content", .module = content } },
    }) });
    exe.root_module.addOptions("assets", assets);
    exe.entry = .disabled;
    exe.rdynamic = true;
    exe.max_memory = 64 * 1024 * 1024;
    const install = b.addInstallArtifact(exe, .{});
    b.getInstallStep().dependOn(&install.step);
    b.step("wasm", "Build safe Workers WASM").dependOn(&install.step);
    const generate = b.addSystemCommand(&.{ "node", "scripts/generate.mjs" });
    generate.step.dependOn(&install.step);
    b.getInstallStep().dependOn(&generate.step);
    const tests = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path("src/feed.zig"), .target = b.graph.host, .optimize = .Debug }) });
    const fixture = b.addOptions();
    fixture.addOption([]const u8, "xml", @embedFile("tests/fixtures/atom.xml"));
    tests.root_module.addOptions("fixture", fixture);
    const test_step = b.step("test", "Host unit and WASM integration tests");
    test_step.dependOn(&b.addRunArtifact(tests).step);
    const integration = b.addSystemCommand(&.{ "node", "--test", "tests/integration.test.mjs" });
    integration.step.dependOn(&generate.step);
    test_step.dependOn(&integration.step);
    const dev = b.addSystemCommand(&.{ "node", "scripts/dev.mjs" });
    dev.step.dependOn(&generate.step);
    b.step("dev", "Start local Wrangler without remote resources").dependOn(&dev.step);
}
