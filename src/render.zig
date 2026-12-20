const std = @import("std");
const feed = @import("feed.zig");
const assets = @import("assets");
const data = @import("content");
const A = std.mem.Allocator;
pub const paths = [_][]const u8{ "/", "/about", "/visit", "/exhibitions", "/exhibitions/nature", "/exhibitions/history", "/exhibitions/animals", "/facilities", "/journal", "/access", "/about-this-site", "/en/", "/404" };
pub const titles = [_][]const u8{ "東村立山と水の生活博物館のご案内", "博物館について", "来館案内", "展示案内", "やんばるの自然", "東村の歴史と暮らし", "博物館の生き物", "施設紹介", "博物館だより", "アクセス", "このサイトについて", "Visit the museum", "ページが見つかりません" };
const Museum = struct { name: []const u8, maps_url: []const u8, address: []const u8, phone: []const u8, hours: []const u8, last_entry: []const u8, closed: []const u8, fees: []const u8, resident_fees: []const u8, group_fees: []const u8, special_fees: []const u8, intro: []const u8, history: []const u8 };
const Exhibit = struct { slug: []const u8, number: []const u8, title: []const u8, subtitle: []const u8, body: []const u8 };
const Site = struct { origin: []const u8, production: bool, contact_url: ?[]const u8, publication_mode: feed.PublicationMode };
const Source = struct { source_url: []const u8, verified_at: []const u8, notes: []const u8 };
const English = struct { name: []const u8, intro: []const u8, hours: []const u8, closed: []const u8, fees: []const u8, address: []const u8, access: []const u8, exhibitions: []const u8, notice: []const u8 };
fn json(comptime T: type, a: A, raw: []const u8) !T {
    return (try std.json.parseFromSlice(T, a, raw, .{ .ignore_unknown_fields = true })).value;
}
fn e(a: A, s: []const u8) ![]const u8 {
    return feed.escape(a, s);
}
fn p(a: A, comptime fmt: []const u8, args: anytype) ![]const u8 {
    return std.fmt.allocPrint(a, fmt, args);
}
fn add(a: A, out: *std.ArrayList(u8), s: []const u8) !void {
    try out.appendSlice(a, s);
}
const navigation_links = "<a href=\"/about\">博物館について</a><a href=\"/exhibitions\">展示案内</a><a href=\"/visit\">来館案内</a><a href=\"/journal\">博物館だより</a><a href=\"/access\">アクセス</a>";
pub const notice = "本サイトは、地域有志のMimocが制作・運営する非公式情報サイトです。博物館および東村役場が運営する公式Webサイトではありません。最新の公式情報は、公式ブログまたは東村役場の案内をご確認ください。";
fn info(a: A, m: Museum) ![]const u8 {
    return p(a, "<div class=\"visit-grid\"><div><span class=\"label\">開館時間</span><p class=\"hours\">{s}</p><p>最終入館 {s}</p></div><div><span class=\"label\">休館日</span><p>{s}</p></div><div><span class=\"label\">入館料</span><p>{s}</p><a href=\"/visit\">料金の詳細を見る <span aria-hidden=\"true\">↗</span></a></div></div><p class=\"fine\">臨時休館・展示変更の場合があります。お出かけ前に公式ブログまたはお電話でご確認ください。</p>", .{ try e(a, m.hours), try e(a, m.last_entry), try e(a, m.closed), try e(a, m.fees) });
}
fn exhibitList(a: A, ex: []const Exhibit) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (ex) |x| try add(a, &out, try p(a, "<a class=\"exhibit\" href=\"/exhibitions/{s}\"><span class=\"specimen\" aria-hidden=\"true\">{s}</span><div><span class=\"label\">展示 {s}</span><h3>{s}</h3><p>{s}</p></div><span class=\"arrow\" aria-hidden=\"true\">↗</span></a>", .{ x.slug, x.number, x.number, try e(a, x.title), try e(a, x.subtitle) }));
    return out.toOwnedSlice(a);
}
fn journal(a: A, articles: []const feed.Article, synced: ?[]const u8, current_page: usize, home: bool) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    if (articles.len == 0) try add(a, &out, "<p class=\"empty\">記事一覧は初回同期の準備中です。<a href=\"https://yamamizuh.hatenablog.com/\">公式ブログで最新のだよりを読む ↗</a></p>");
    const start = @min(articles.len, (current_page - 1) * 10);
    const end = @min(articles.len, if (home) @as(usize, 3) else start + 10);
    try add(a, &out, "<ol class=\"journal-list\">");
    for (articles[start..end]) |article| {
        try add(a, &out, try p(a, "<li><time datetime=\"{s}\">{s}</time><div><a href=\"{s}\">{s}<span aria-hidden=\"true\"> ↗</span></a>", .{ try e(a, article.published_at), try e(a, article.published_at[0..10]), try e(a, article.source_url), try e(a, article.title) }));
        for (article.categories) |category| try add(a, &out, try p(a, "<span class=\"category\">{s}</span>", .{try e(a, category)}));
        if (article.updated_at) |updated| try add(a, &out, try p(a, "<small>記事更新：<time datetime=\"{s}\">{s}</time></small>", .{ try e(a, updated), try e(a, updated) }));
        try add(a, &out, "</div></li>");
    }
    try add(a, &out, "</ol>");
    if (!home and articles.len > 10) {
        try add(a, &out, "<nav class=\"pagination\" aria-label=\"記事一覧のページ\">");
        const count = (articles.len + 9) / 10;
        for (1..count + 1) |n| {
            const url = if (n == 1) "/journal" else try p(a, "/journal/page/{d}", .{n});
            try add(a, &out, try p(a, "<a href=\"{s}\"{s}>{d}</a>", .{ url, if (n == current_page) " aria-current=\"page\"" else "", n }));
        }
        try add(a, &out, navigation_links);
        try add(a, &out, "</nav>");
    }
    if (synced) |date| try add(a, &out, try p(a, "<p class=\"fine\">最終内容同期：<time datetime=\"{s}\">{s}</time>（UTC）<br>取得障害時は最後に正常取得した情報を表示します。公式ブログで最新情報をご確認ください。</p>", .{ try e(a, date), try e(a, date) }));
    if (synced == null and articles.len > 0) try add(a, &out, "<p class=\"fine\">初期リンク一覧：2026-12-20に公式Atomフィードから取り込み。定期同期の開始前は、この確認時点の記事を表示します。</p>");
    return out.toOwnedSlice(a);
}
// Apply one policy to all external website links, including journal entries.
fn externalLinks(a: A, html: []const u8, origin: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var cursor: usize = 0;
    while (std.mem.indexOfPos(u8, html, cursor, "<a ")) |start| {
        const end = (std.mem.indexOfScalarPos(u8, html, start, '>') orelse return error.InvalidGeneratedHtml);
        const tag = html[start..end];
        try out.appendSlice(a, html[cursor..start]);
        var external = false;
        if (std.mem.indexOf(u8, tag, "href=\"")) |attribute| {
            const value_start = attribute + 6;
            const value_end = std.mem.indexOfScalarPos(u8, tag, value_start, '"') orelse return error.InvalidGeneratedHtml;
            const url = tag[value_start..value_end];
            const same_origin = std.mem.startsWith(u8, url, origin) and (url.len == origin.len or std.mem.indexOfScalar(u8, "/?#", url[origin.len]) != null);
            external = (std.mem.startsWith(u8, url, "https://") or std.mem.startsWith(u8, url, "http://")) and !same_origin;
        }
        try out.appendSlice(a, tag);
        if (external) try out.appendSlice(a, " target=\"_blank\" rel=\"noopener noreferrer\"");
        try out.append(a, '>');
        cursor = end + 1;
    }
    try out.appendSlice(a, html[cursor..]);
    return out.toOwnedSlice(a);
}
pub fn page(a: A, index: usize, articles: []const feed.Article, synced: ?[]const u8, page_number: usize) ![]const u8 {
    const m = try json(Museum, a, data.museum);
    const ex = try json([]Exhibit, a, data.exhibitions);
    const site = try json(Site, a, data.site);
    if (site.publication_mode != .link_only) return error.FullContentNotAuthorized;
    const en = index == 11;
    const home = index == 0;
    const path = if (index == 8 and page_number > 1) try p(a, "/journal/page/{d}", .{page_number}) else paths[index];
    const title = if (index == 8 and page_number > 1) try p(a, "博物館だより — {d}ページ", .{page_number}) else titles[index];
    const description = if (en) "An unofficial community guide to the museum in Higashi Village, Okinawa." else "東村の自然と暮らしを知る、非公式の博物館案内。開館時間・休館日・料金・アクセスと公式ブログへのリンク。";
    const canonical = try p(a, "{s}{s}", .{ site.origin, path });
    var out: std.ArrayList(u8) = .empty;
    try add(a, &out, try p(a, "<!doctype html><html lang=\"{s}\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>{s} | 山と水の生活博物館・非公式案内</title><meta name=\"description\" content=\"{s}\"><meta name=\"robots\" content=\"{s}\"><link rel=\"canonical\" href=\"{s}\"><meta property=\"og:title\" content=\"{s} | 非公式案内\"><meta property=\"og:description\" content=\"{s}\"><meta property=\"og:type\" content=\"website\"><meta property=\"og:url\" content=\"{s}\"><meta property=\"og:locale\" content=\"{s}\"><link rel=\"alternate\" type=\"application/ld+json\" href=\"/site.jsonld\"><link rel=\"icon\" href=\"/favicon.svg\" type=\"image/svg+xml\"><link rel=\"stylesheet\" href=\"{s}\">", .{ if (en) "en" else "ja", try e(a, title), description, if (site.production) "index,follow" else "noindex,nofollow", try e(a, canonical), try e(a, title), description, try e(a, canonical), if (en) "en_US" else "ja_JP", assets.css }));
    if (index != 12) try add(a, &out, try p(a, "<link rel=\"alternate\" hreflang=\"ja\" href=\"{s}{s}\"><link rel=\"alternate\" hreflang=\"en\" href=\"{s}/en{s}\"><link rel=\"alternate\" hreflang=\"x-default\" href=\"{s}{s}\">", .{ site.origin, path, site.origin, path, site.origin, path }));
    try add(a, &out, "</head><body itemscope itemtype=\"https://schema.org/WebSite\"><meta itemprop=\"name\" content=\"Yamamizu — 非公式博物館案内\"><meta itemprop=\"description\" content=\"Mimocが運営する地域有志の非公式情報サイト\"><a class=\"skip\" href=\"#main\">本文へ / Skip to content</a><header class=\"site-header wrap\" lang=\"ja\"><a class=\"brand\" href=\"/\"><svg viewBox=\"0 0 52 52\" width=\"46\" height=\"46\" aria-hidden=\"true\"><path d=\"M3 31 16 12 27 27 36 16 49 32M4 39q11-8 23 0t22 0M4 46q11-8 23 0t22 0\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\"/></svg><span>東村立<span class=\"brand-title\">山と水の生活博物館</span><span class=\"brand-sub\">YAMAMIZU · COMMUNITY GUIDE</span></span></a><nav class=\"desktop-nav\" aria-label=\"メインナビゲーション\">");
    try add(a, &out, "</nav>");
    const language_link = try p(a, "<a class=\"language\" href=\"/en{s}?lang=en\" lang=\"en\" hreflang=\"en\">EN</a>", .{if (index == 12) "/" else path});
    try add(a, &out, language_link);
    try add(a, &out, "<details class=\"mobile-menu\"><summary aria-label=\"メニューを開閉\" aria-controls=\"mobile-navigation\"><svg width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" aria-hidden=\"true\"><path class=\"menu-lines\" d=\"M3 6h18M3 12h18M3 18h18\"/><path class=\"menu-close\" d=\"m5 5 14 14M19 5 5 19\"/></svg></summary><nav id=\"mobile-navigation\" aria-label=\"モバイルナビゲーション\">");
    try add(a, &out, navigation_links);
    try add(a, &out, language_link);
    try add(a, &out, "</nav></details></header>");
    try add(a, &out, if (en) "<aside class=\"unofficial\"><div class=\"wrap\"><span>UNOFFICIAL GUIDE</span> A community website by Mimoc. <a href=\"/about-this-site\">About this website ↗</a></div></aside>" else "<aside class=\"unofficial\"><div class=\"wrap\"><span>非公式サイト</span> 地域有志による博物館の情報案内です。<a href=\"/about-this-site\">このサイトについて ↗</a></div></aside>");
    try add(a, &out, "<main id=\"main\" tabindex=\"-1\">");
    if (home) {
        try add(a, &out, try p(a, "<section class=\"hero wrap\"><div class=\"hero-copy\"><h1><span class=\"museum-prefix\">東村立</span>山と水の生活博物館</h1><p>開館時間・料金・アクセスと、公式ブログの記事をまとめた非公式の案内サイトです。</p><div class=\"hero-actions\"><a class=\"map-link\" href=\"{s}\">Googleマップを開く ↗</a><a class=\"text-link\" href=\"/visit\">来館案内を見る</a></div><div class=\"hero-details\"><span class=\"label\">開館時間</span><p class=\"hours\">{s}<small>最終入館 {s}</small></p><p>{s}<br><a href=\"tel:{s}\">電話：{s}</a></p></div></div><figure class=\"museum-photo\"><img src=\"" ++ assets.photo ++ "\" srcset=\"" ++ assets.photo_small ++ " 750w, " ++ assets.photo ++ " 1500w\" sizes=\"(max-width: 767px) calc(100vw - 40px), 600px\" width=\"1500\" height=\"1125\" fetchpriority=\"high\" alt=\"芝生の広場と山林に囲まれた博物館の外観\"></figure></section><section class=\"visitor-band\"><div class=\"wrap\"><div class=\"section-heading\"><h2>来館前にご確認ください</h2></div>", .{ try e(a, m.maps_url), try e(a, m.hours), try e(a, m.last_entry), try e(a, m.address), m.phone, m.phone }));
        try add(a, &out, try info(a, m));
        try add(a, &out, "</div></section><section class=\"intro wrap section\"><p class=\"eyebrow\">ABOUT THE MUSEUM</p><h2>博物館について</h2>");
        try add(a, &out, try p(a, "<div><p>{s}</p><a class=\"text-link\" href=\"/about\">山と水の生活博物館とは ↗</a></div></section>", .{try e(a, m.intro)}));
        try add(a, &out, "<section class=\"section wrap\"><div class=\"section-heading horizontal\"><div><p class=\"eyebrow\">MUSEUM JOURNAL</p><h2>博物館だより</h2></div><a href=\"/journal\">だよりをすべて読む ↗</a></div><p class=\"fine\">自然の観察、日々のできごと。博物館の公式ブログから。</p>");
        try add(a, &out, try journal(a, articles, synced, 1, true));
        try add(a, &out, "</section><section class=\"section wrap\"><div class=\"section-heading\"><p class=\"eyebrow\">PERMANENT EXHIBITIONS</p><h2>主な展示</h2></div><div class=\"exhibit-list\">");
        try add(a, &out, try exhibitList(a, ex));
        try add(a, &out, "</div></section><section class=\"access-band\"><div class=\"wrap access-inner\"><div><p class=\"eyebrow\">FIND US IN HIGASHI</p><h2>所在地・アクセス</h2>");
        try add(a, &out, try p(a, "<p>{s}</p><div class=\"hero-actions\"><a class=\"map-link\" href=\"{s}\">Googleマップを開く ↗</a><a href=\"/access\">アクセスの詳細</a></div></div><div><span class=\"label\">お問い合わせ（博物館）</span><p class=\"telephone\"><a href=\"tel:{s}\">{s}</a></p><p>ご来館・展示については博物館へ。<br>サイトの訂正は運営者へお知らせください。</p></div></div></section>", .{ try e(a, m.address), try e(a, m.maps_url), m.phone, m.phone }));
    } else {
        try add(a, &out, try p(a, "<div class=\"wrap page\"><nav class=\"breadcrumb\" aria-label=\"パンくず\"><a href=\"/\">Home</a><span aria-hidden=\"true\"> / </span><span>{s}</span></nav><header class=\"page-title\"><p class=\"eyebrow\">博物館の非公式案内</p><h1>{s}</h1></header><div class=\"prose\">", .{ try e(a, title), try e(a, title) }));
        switch (index) {
            1 => try add(a, &out, try p(a, "<p class=\"lead\">{s}</p><h2>主な展示について</h2><p>やんばるの森や川の自然、東村の歴史や日々の暮らしを、標本や道具から知ることができます。</p><h2>設立・沿革について</h2><p>{s}</p><a href=\"/exhibitions\">展示案内へ ↗</a>", .{ try e(a, m.intro), try e(a, m.history) })),
            2 => {
                try add(a, &out, try info(a, m));
                try add(a, &out, try p(a, "<h2>料金について</h2><p>{s}</p><p>{s}</p><p>{s}</p><h2>ご来館の確認</h2><p>通常の休館日でも特別開館する場合があります。開館状況は自動判定していません。</p><p><a href=\"https://yamamizuh.hatenablog.com/\">公式ブログでお知らせを確認 ↗</a></p><p><a href=\"tel:{s}\">博物館へ電話：{s}</a></p>", .{ try e(a, m.resident_fees), try e(a, m.group_fees), try e(a, m.special_fees), m.phone, m.phone }));
            },
            3 => {
                try add(a, &out, "<p class=\"lead\">森と川の自然から、暮らしの道具まで。</p><div class=\"exhibit-list\">");
                try add(a, &out, try exhibitList(a, ex));
                try add(a, &out, "</div>");
            },
            4, 5, 6 => {
                const x = ex[index - 4];
                try add(a, &out, try p(a, "<p class=\"lead\">{s}</p><p>{s}</p><p class=\"fine\">展示の入れ替えや生き物の状況によって、見学内容が変わる場合があります。</p><a href=\"/exhibitions\">展示案内へ戻る</a>", .{ try e(a, x.subtitle), try e(a, x.body) }));
            },
            7 => {
                const f = try json(struct { body: []const u8 }, a, data.facilities);
                try add(a, &out, try p(a, "<p class=\"lead\">館内設備・周辺施設</p><p>{s}</p><p>段差や介助など、個別の対応については博物館にご相談ください。</p>", .{try e(a, f.body)}));
            },
            8 => {
                try add(a, &out, "<p class=\"lead\">博物館の毎日を、公式ブログから。</p><p>イベントのお知らせに加え、野鳥や植物の観察、生き物の飼育、地域での活動がつづられています。記事のリンクは公式ブログへ移動します。本文・写真は転載していません。</p>");
                try add(a, &out, try journal(a, articles, synced, page_number, false));
            },
            9 => try add(a, &out, try p(a, "<p class=\"lead\">{s}</p><p><a class=\"map-link\" href=\"{s}\">Googleマップを開く ↗</a></p><h2>お車で</h2><p>県道70号から福地川海浜公園方面へ進む案内があります。旧公式の道順では曲がり角から約1.5kmです。駐車場は約50台、大型バス対応の案内があります。</p><h2>公共交通・道路状況</h2><p>バスの経路・時刻や道路の通行状況は未確認です。出発前に東村役場や交通事業者の最新案内をご確認ください。</p><p><a href=\"https://www.vill.higashi.okinawa.jp/\">東村役場公式サイト ↗</a></p><p><a href=\"tel:{s}\">博物館へ電話：{s}</a></p>", .{ try e(a, m.address), try e(a, m.maps_url), m.phone, m.phone })),
            10 => {
                try add(a, &out, try p(a, "<p class=\"lead\">地域の情報を、途切れさせないために。</p><p>{s}</p><h2>制作と運営</h2><p>Mimocが、広告・収益化なしで制作・運営しています。施設情報は確認できた事実をもとに独自の文章で整理しています。公式ブログの本文・写真・博物館ロゴは使用していません。トップの外観写真は、提供者からこのサイトへの掲載指示を受けた画像です。ソースコードのMITライセンスはこの写真に適用しません。</p><h2>訂正・掲載停止のご連絡</h2>", .{notice}));
                if (site.contact_url) |url| {
                    try add(a, &out, try p(a, "<p><a href=\"{s}\">運営者への連絡窓口 ↗</a></p>", .{try e(a, url)}));
                } else try add(a, &out, "<p>運営者の連絡窓口は公開準備中です。公開前に設定します。博物館への電話は、この非公式サイトの運営窓口ではありません。</p>");
                try add(a, &out, "<h2>情報の出典と確認方法</h2><p>確認日：2026年12月20日。旧公式サイトは直接取得できず、検索結果に保存された情報を参照した項目があります。役場の休館日案内は簡略表記で、旧公式には翌火曜の追加休館・臨時休館の説明があります。公式告知で特別開館する場合もあるため、通常案内から当日の開館を断定しません。</p><ul>");
                const sources = try json([]Source, a, data.sources);
                for (sources) |s| try add(a, &out, try p(a, "<li><a href=\"{s}\">{s}</a>（{s}）<p>{s}</p></li>", .{ try e(a, s.source_url), try e(a, s.source_url), s.verified_at, try e(a, s.notes) }));
                try add(a, &out, "</ul><h2>権利とプライバシー</h2><p>ソースコードはMITライセンスです。第三者の著作物には適用しません。広告・トラッキング・閲覧者入力フォームは設けていません。言語選択を保存する機能用Cookieのみ使用します。Cloudflareは通信の提供に必要なログを処理する場合があります。</p>");
            },
            11 => {
                const eng = try json(English, a, data.english);
                try add(a, &out, try p(a, "<p class=\"lead\">{s}</p><p>{s}</p><h2>Opening hours</h2><p>{s}</p><h2>Closed days</h2><p>{s}</p><h2>Admission</h2><p>{s}</p><h2>Address &amp; access</h2><p>{s}</p><p>{s}</p><p><a href=\"tel:+81980512828\">Telephone: +81 980 51 2828</a></p><p><a class=\"map-link\" href=\"{s}\">Open in Google Maps ↗</a></p><h2>Exhibitions</h2><p>{s}</p><h2>Official journal</h2><p><a href=\"https://yamamizuh.hatenablog.com/\">Read the museum blog (Japanese) ↗</a></p><h2>About this website</h2><p>{s}</p><p>Sources checked: 20 December 2026. Details from the former official website were available through search results only. Please confirm current information with the museum.</p>", .{ try e(a, eng.name), try e(a, eng.intro), try e(a, eng.hours), try e(a, eng.closed), try e(a, eng.fees), try e(a, eng.address), try e(a, eng.access), try e(a, m.maps_url), try e(a, eng.exhibitions), try e(a, eng.notice) }));
            },
            else => try add(a, &out, "<p>お探しのページは見つかりませんでした。</p><a href=\"/\">トップページへ戻る</a>"),
        }
        try add(a, &out, "<aside class=\"source-note\"><p>情報確認日：2026-12-20。<a href=\"/about-this-site\">出典と確認上の注意</a>をご覧ください。ご来館前には公式の最新情報をご確認ください。</p></aside></div></div>");
    }
    try add(a, &out, try p(a, "</main><footer lang=\"ja\"><div class=\"wrap footer-grid\"><div><p class=\"footer-name\">東村立 山と水の生活博物館<span>非公式コミュニティガイド</span></p><p>{s}<br><a href=\"tel:{s}\">{s}</a>（博物館）</p></div><nav aria-label=\"フッター\"><a href=\"{s}\">Googleマップ ↗</a><a href=\"/facilities\">施設紹介</a><a href=\"/about-this-site\">このサイトについて・出典</a><a href=\"https://yamamizuh.hatenablog.com/\">公式ブログ ↗</a><a href=\"https://www.vill.higashi.okinawa.jp/\">東村役場 ↗</a></nav></div><div class=\"wrap footer-bottom\"><p>{s}</p><span>Yamamizu · Maintained by Mimoc</span></div></footer></body></html>", .{ try e(a, m.address), m.phone, m.phone, try e(a, m.maps_url), if (en) "Unofficial community guide. Not operated by the museum or Higashi Village." else notice }));
    return externalLinks(a, out.items, site.origin);
}

pub fn englishPage(a: A, index: usize, articles: []const feed.Article, synced: ?[]const u8, page_number: usize) ![]const u8 {
    const ja = try page(a, index, articles, synced, page_number);
    const path = if (index == 8 and page_number > 1) try p(a, "/journal/page/{d}", .{page_number}) else paths[index];
    return @import("localize.zig").english(a, ja, index, path, page_number);
}
