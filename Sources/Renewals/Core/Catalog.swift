import Foundation

struct Service: Identifiable, Hashable {
    let name: String, domain: String, category: String, colorHex: String
    var id: String { name }
}

/// Known services, used to fill in logo, colour and category from a name.
enum Catalog {
    static let categories = ["Productivity", "Entertainment", "Cloud & Utilities", "News & Reading",
                             "Music", "Health & Lifestyle", "AI", "Developer"]

    static let services: [Service] = data.split(separator: "\n").map {
        let f = $0.split(separator: "|").map(String.init)
        return Service(name: f[0], domain: f[1], category: categories[Int(f[2])!], colorHex: f[3])
    }

    static func search(_ query: String) -> [Service] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return Array(services.prefix(24)) }
        let hits = services.filter { $0.name.localizedCaseInsensitiveContains(q) }
        return hits.filter { $0.name.lowercased().hasPrefix(q.lowercased()) } + hits.filter { !$0.name.lowercased().hasPrefix(q.lowercased()) }
    }

    /// Matches "Netflix Premium" to Netflix; the longest service name wins (YouTube Music over YouTube).
    static func match(_ name: String) -> Service? {
        let words = " " + normal(name) + " "
        return services.filter { words.contains(" " + normal($0.name) + " ") }.max { $0.name.count < $1.name.count }
    }

    private static func normal(_ s: String) -> String {
        s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "+" }.joined(separator: " ")
    }

    // Name | domain | category index | colour. The first 24 are the "popular" grid.
    private static let data = """
    Netflix|netflix.com|1|E50914
    Spotify|spotify.com|4|1DB954
    YouTube Premium|youtube.com|1|FF0033
    Claude|claude.ai|6|D97757
    ChatGPT|chatgpt.com|6|10A37F
    iCloud+|icloud.com|2|3E9BF5
    Apple Music|music.apple.com|4|FA2D48
    Apple One|apple.com|1|8E8E93
    GitHub|github.com|7|6E5494
    Cursor|cursor.com|7|7A7A7A
    Figma|figma.com|0|A259FF
    Adobe Creative Cloud|adobe.com|0|FA0F00
    Notion|notion.so|0|8C8C8C
    Amazon Prime|amazon.com|1|00A8E1
    Disney+|disneyplus.com|1|113CCF
    Google One|one.google.com|2|4285F4
    Microsoft 365|microsoft.com|0|0078D4
    LinkedIn Premium|linkedin.com|0|0A66C2
    Dropbox|dropbox.com|2|0061FF
    1Password|1password.com|2|1A8CFF
    Vercel|vercel.com|7|7A7A7A
    Duolingo|duolingo.com|5|58CC02
    Strava|strava.com|5|FC4C02
    PlayStation Plus|playstation.com|1|0070D1
    Acorn TV|acorn.tv|1|3A7D44
    Ahrefs|ahrefs.com|0|FF8800
    Airtable|airtable.com|0|FCB400
    Apple Arcade|apple.com|1|FF4B4B
    Apple Developer Program|developer.apple.com|7|0A84FF
    Apple Fitness+|apple.com|5|A3E635
    Apple News+|apple.com|3|FA2D48
    Apple TV+|tv.apple.com|1|8E8E93
    Asana|asana.com|0|F06A6A
    Audible|audible.com|3|F8991C
    AWS|aws.amazon.com|7|FF9900
    Backblaze|backblaze.com|2|E21E29
    Basecamp|basecamp.com|0|1D2D35
    Bear|bear.app|0|DD4C4F
    Bitwarden|bitwarden.com|2|175DDC
    Blinkist|blinkist.com|3|2CE080
    Calm|calm.com|5|4A90D9
    Canva|canva.com|0|00C4CC
    CleanMyMac|macpaw.com|2|E94F8A
    Cloudflare|cloudflare.com|7|F38020
    Cloudways|cloudways.com|7|2F39BF
    Coursera|coursera.org|5|0056D2
    Craft|craft.do|0|5B6CFF
    Crunchyroll|crunchyroll.com|1|F47521
    DAZN|dazn.com|1|9A9A2E
    Deezer|deezer.com|4|A238FF
    DigitalOcean|digitalocean.com|7|0080FF
    Discord Nitro|discord.com|1|5865F2
    Elementor|elementor.com|7|92003B
    ElevenLabs|elevenlabs.io|6|7A7A7A
    Envato Elements|elements.envato.com|0|82B541
    ExpressVPN|expressvpn.com|2|DA3940
    Fastmail|fastmail.com|2|0067B9
    Feedly|feedly.com|3|2BB24C
    Framer|framer.com|0|0055FF
    GitHub Copilot|github.com|7|6E5494
    GitLab|gitlab.com|7|FC6D26
    Google AI Pro|gemini.google.com|6|4285F4
    Google Workspace|workspace.google.com|0|4285F4
    Grammarly|grammarly.com|0|15C39A
    HBO Max|hbomax.com|1|7B2CBF
    Headspace|headspace.com|5|F47D31
    Hetzner|hetzner.com|7|D50C2D
    Hostinger|hostinger.com|7|673DE6
    Hulu|hulu.com|1|1CE783
    JetBrains|jetbrains.com|7|FE2857
    Kagi|kagi.com|2|FFB319
    Kindle Unlimited|amazon.com|3|FF9900
    Kinsta|kinsta.com|7|5333ED
    Laravel Forge|forge.laravel.com|7|18B69B
    Linear|linear.app|0|5E6AD2
    Loom|loom.com|0|625DF5
    Mailchimp|mailchimp.com|0|C9A800
    Medium|medium.com|3|7A7A7A
    Midjourney|midjourney.com|6|5B6CB0
    Miro|miro.com|0|E0B800
    MUBI|mubi.com|1|2E5BFF
    Mullvad VPN|mullvad.net|2|294D73
    Namecheap|namecheap.com|7|DE3723
    Netlify|netlify.com|7|00AD9F
    New York Times|nytimes.com|3|7A7A7A
    Nintendo Switch Online|nintendo.com|1|E60012
    NordVPN|nordvpn.com|2|4687FF
    Obsidian|obsidian.md|0|7C3AED
    OpenAI API|openai.com|6|10A37F
    Paramount+|paramountplus.com|1|0064FF
    Patreon|patreon.com|1|FF424D
    Peacock|peacocktv.com|1|C9A800
    Perplexity|perplexity.ai|6|20808D
    PlanetScale|planetscale.com|7|7A7A7A
    Proton|proton.me|2|6D4AFF
    Railway|railway.com|7|853BCE
    Raycast|raycast.com|0|FF6363
    Readwise|readwise.io|3|C9A800
    Replit|replit.com|7|F26207
    Semrush|semrush.com|0|FF642D
    Sentry|sentry.io|7|6A5FC1
    Setapp|setapp.com|2|C08A5A
    Shopify|shopify.com|0|95BF47
    SiteGround|siteground.com|7|7B4FD6
    Skillshare|skillshare.com|5|00B87A
    Slack|slack.com|0|E01E5A
    SoundCloud|soundcloud.com|4|FF5500
    Squarespace|squarespace.com|7|7A7A7A
    Substack|substack.com|3|FF6719
    Supabase|supabase.com|7|3ECF8E
    Tailscale|tailscale.com|7|5A5AD6
    Telegram Premium|telegram.org|1|26A5E4
    The Economist|economist.com|3|E3120B
    The Guardian|theguardian.com|3|1F5FBF
    Tidal|tidal.com|4|7A7A7A
    Todoist|todoist.com|0|E44332
    Trello|trello.com|0|0079BF
    Twitch|twitch.tv|1|9146FF
    Webflow|webflow.com|7|146EF5
    WordPress.com|wordpress.com|7|3858E9
    WP Engine|wpengine.com|7|0ECAD4
    X Premium|x.com|1|7A7A7A
    Xbox Game Pass|xbox.com|1|107C10
    YouTube Music|music.youtube.com|4|FF0033
    Zapier|zapier.com|0|FF4F00
    Zoom|zoom.us|0|0B5CFF
    """
}
