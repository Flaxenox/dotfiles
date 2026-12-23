// Live-reloads Matugen palette into open MYNT New Tab pages
(() => {
  let lastCss = "";
  const styleId = "matugen-live-override";

  async function refresh() {
    try {
      const res = await fetch("matugen.css?t=" + Date.now(), { cache: "no-store" });
      if (!res.ok) return;
      const css = await res.text();
      if (!css || css === lastCss) return;
      lastCss = css;
      let el = document.getElementById(styleId);
      if (!el) {
        el = document.createElement("style");
        el.id = styleId;
        document.head.appendChild(el);
      }
      el.textContent = css;
    } catch (_) {}
  }

  refresh();
  setInterval(refresh, 1500);
})();
