// === Transparency off ===
user_pref("browser.tabs.allow_transparent_browser", false);

// === Re-enable DNS prefetch, link prefetch & speculative connections ===
user_pref("network.dns.disablePrefetch", false);
user_pref("network.dns.disablePrefetchFromHTTPS", false);
user_pref("network.http.speculative-parallel-limit", 6);
user_pref("network.prefetch-next", true);

// === Disable Firefox on-device ML Link Preview ===
user_pref("browser.ml.linkPreview.enabled", false);

// === Disable stale scheduled backup (old user path) ===
user_pref("browser.backup.scheduled.enabled", false);

// === Tab Unloader (15 minutes) ===
user_pref("zen.tab-unloader.enabled", true);
user_pref("zen.tab-unloader.timeout-minutes", 15);
user_pref("browser.tabs.unloadOnLowMemory", true);

// === Fastfox Performance Tweaks (tuned for 32 GB RAM + Intel Arc 140V) ===
user_pref("content.notify.interval", 100000);
user_pref("gfx.canvas.accelerated.cache-size", 512);
user_pref("gfx.content.skia-font-cache-size", 20);
user_pref("browser.cache.jsbc_compression_level", 3);
user_pref("media.memory_cache_max_size", 65536);
user_pref("media.cache_readahead_limit", 7200);
user_pref("media.cache_resume_threshold", 3600);
user_pref("image.mem.decode_bytes_at_a_time", 32768);
user_pref("network.http.max-connections", 1800);
user_pref("network.http.max-persistent-connections-per-server", 10);
user_pref("network.http.max-urgent-start-excessive-connections-per-host", 5);
user_pref("network.http.pacing.requests.enabled", false);
user_pref("network.dnsCacheExpiration", 3600);
user_pref("network.ssl_tokens_cache_capacity", 10240);
