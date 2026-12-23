// Live-reload Matugen colors from colors.css without restarting or stalling Spotify.
(function matugenLiveReload() {
    const POLL_MS = 200;
    let lastCss = "";
    let varsEl = null;
    let inFlight = false;

    // Scope color transitions only to top-level layout shells (never `*` with `!important`)
    // so Spotify doesn't thrash style/layout across thousands of React DOM nodes.
    const transitionStyle = document.createElement("style");
    transitionStyle.id = "matugen-live-transitions";
    transitionStyle.textContent = `
        body,
        .Root__main-view,
        .Root__nav-bar,
        .Root__now-playing-bar,
        .main-topBar-container {
            transition: color 0.28s ease, background-color 0.28s ease, border-color 0.28s ease;
        }
    `;
    if (document.head && !document.getElementById(transitionStyle.id)) {
        document.head.appendChild(transitionStyle);
    }

    function applyColors(cssText) {
        const root = document.documentElement;
        if (!root || !document.head) return;

        if (!document.getElementById(transitionStyle.id)) {
            document.head.appendChild(transitionStyle);
        }

        if (!varsEl) {
            varsEl = document.createElement("style");
            varsEl.id = "matugen-live-vars";
            document.head.appendChild(varsEl);
        }
        varsEl.textContent = cssText;

        const re = /(--spice-[a-z0-9-]+)\s*:\s*([^;}\n]+)/gi;
        let match;
        while ((match = re.exec(cssText)) !== null) {
            root.style.setProperty(match[1].trim(), match[2].trim());
        }
    }

    async function poll() {
        if (inFlight) return;
        inFlight = true;
        try {
            const res = await fetch(`colors.css?t=${Date.now()}`, { cache: "no-store" });
            if (!res.ok) return;
            const cssText = await res.text();
            if (!cssText || cssText === lastCss) return;
            const isFirst = lastCss === "";
            lastCss = cssText;
            if (!isFirst) {
                applyColors(cssText);
            }
        } catch (_) {
            // Ignore transient reads while spicetify refreshes colors.css
        } finally {
            inFlight = false;
        }
    }

    window.addEventListener("focus", poll);
    document.addEventListener("visibilitychange", poll);
    poll();
    setInterval(poll, POLL_MS);
})();
