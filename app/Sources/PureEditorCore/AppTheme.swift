import Foundation
import AppKit

public enum ReadingWidth: String, CaseIterable, Sendable, Identifiable {
    case standard
    case wide

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .standard: "标准"
        case .wide: "宽屏"
        }
    }

    public var symbolName: String {
        switch self {
        case .standard: "text.aligncenter"
        case .wide: "arrow.left.and.right"
        }
    }

    public func cssMaxWidth(for theme: AppTheme) -> String {
        switch self {
        case .standard:
            switch theme {
            case .apple: "760px"
            case .bear: "700px"
            case .linear: "780px"
            }
        case .wide:
            "100%"
        }
    }
}

public enum AppTheme: String, CaseIterable, Sendable, Identifiable {
    case apple
    case bear
    case linear

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .apple: "苹果原生极简"
        case .bear: "类 Bear 精致阅读"
        case .linear: "类 Linear 现代极客"
        }
    }

    public var shortName: String {
        switch self {
        case .apple: "原生极简"
        case .bear: "Bear 阅读"
        case .linear: "Linear 极客"
        }
    }

    public var subtitle: String {
        switch self {
        case .apple: "通透浅灰与系统蓝，自动跟随系统浅深色"
        case .bear: "温润米白纸感与暗红点缀，专注舒适写作"
        case .linear: "深邃石墨黑与靛蓝高亮，现代开发者质感"
        }
    }

    public var swatchHex: String {
        switch self {
        case .apple: "#007AFF"
        case .bear: "#C94A4A"
        case .linear: "#5E6AD2"
        }
    }

    public var preferredAppearanceName: NSAppearance.Name? {
        switch self {
        case .apple: nil // Follows system Light/Dark
        case .bear: .aqua
        case .linear: .darkAqua
        }
    }

    public struct EditorPalette: Sendable {
        public let backgroundHex: String
        public let foregroundHex: String
        public let gutterBackgroundHex: String
        public let gutterForegroundHex: String
        public let gutterActiveHex: String
        public let currentLineHex: String
        public let accentHex: String
        public let secondaryAccentHex: String
        public let mutedHex: String
        public let codeBgHex: String
        public let stringHex: String
        public let numberHex: String
        public let variableHex: String
        public let selectionHex: String
    }

    public func editorPalette(isDarkSystem: Bool) -> EditorPalette {
        switch self {
        case .apple:
            if isDarkSystem {
                return EditorPalette(
                    backgroundHex: "#1C1C1E",
                    foregroundHex: "#EBEBF5",
                    gutterBackgroundHex: "#18181A",
                    gutterForegroundHex: "#636366",
                    gutterActiveHex: "#EBEBF5",
                    currentLineHex: "#252528",
                    accentHex: "#0A84FF",
                    secondaryAccentHex: "#64D2FF",
                    mutedHex: "#8E8E93",
                    codeBgHex: "#2C2C2E",
                    stringHex: "#FF9F0A",
                    numberHex: "#30D158",
                    variableHex: "#BF5AF2",
                    selectionHex: "#0A84FF40"
                )
            } else {
                return EditorPalette(
                    backgroundHex: "#FAFAFA",
                    foregroundHex: "#1D1D1F",
                    gutterBackgroundHex: "#F4F4F6",
                    gutterForegroundHex: "#AEAEB2",
                    gutterActiveHex: "#1D1D1F",
                    currentLineHex: "#EFEFF4",
                    accentHex: "#007AFF",
                    secondaryAccentHex: "#0055B8",
                    mutedHex: "#86868B",
                    codeBgHex: "#ECEEF2",
                    stringHex: "#C45100",
                    numberHex: "#1C7C54",
                    variableHex: "#6E40C9",
                    selectionHex: "#007AFF2E"
                )
            }
        case .bear:
            return EditorPalette(
                backgroundHex: "#F8F6F0",
                foregroundHex: "#332E2A",
                gutterBackgroundHex: "#F2EFE7",
                gutterForegroundHex: "#B1A89E",
                gutterActiveHex: "#5C5249",
                currentLineHex: "#EFEBE0",
                accentHex: "#C94A4A",
                secondaryAccentHex: "#9E3636",
                mutedHex: "#8A8075",
                codeBgHex: "#ECE7DC",
                stringHex: "#A66321",
                numberHex: "#2F7D57",
                variableHex: "#7A4B94",
                selectionHex: "#C94A4A24"
            )
        case .linear:
            return EditorPalette(
                backgroundHex: "#101116",
                foregroundHex: "#E2E4EB",
                gutterBackgroundHex: "#0D0E12",
                gutterForegroundHex: "#4A4E5E",
                gutterActiveHex: "#B5BAC9",
                currentLineHex: "#171923",
                accentHex: "#818CF8",
                secondaryAccentHex: "#5E6AD2",
                mutedHex: "#6B7085",
                codeBgHex: "#1B1D29",
                stringHex: "#7DD3FC",
                numberHex: "#86EFAC",
                variableHex: "#C4B5FD",
                selectionHex: "#5E6AD244"
            )
        }
    }

    public func previewCSS() -> String {
        switch self {
        case .apple:
            return """
            :root {
              color-scheme: light dark;
              --bg: #ffffff;
              --fg: #1d1d1f;
              --muted: #6e6e73;
              --border: #e5e5ea;
              --accent: #007aff;
              --code-bg: #f5f5f7;
              --code-fg: #1d1d1f;
              --quote-bg: #f9f9fb;
              --table-stripe: #fafafa;
              --hl-kw: #007aff;
              --hl-str: #c45100;
              --hl-num: #1c7c54;
              --hl-com: #8e8e93;
              --hl-var: #6e40c9;
              --font-body: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
              --font-mono: "SF Mono", Menlo, Monaco, Consolas, monospace;
              --max-w: 760px;
              --line-h: 1.72;
            }
            @media (prefers-color-scheme: dark) {
              :root {
                --bg: #1e1e1e;
                --fg: #ebebf5;
                --muted: #98989d;
                --border: #323236;
                --accent: #0a84ff;
                --code-bg: #2a2a2e;
                --code-fg: #f2f2f7;
                --quote-bg: #252528;
                --table-stripe: #242428;
                --hl-kw: #64d2ff;
                --hl-str: #ff9f0a;
                --hl-num: #30d158;
                --hl-com: #8e8e93;
                --hl-var: #bf5af2;
              }
            }
            """
        case .bear:
            return """
            :root {
              color-scheme: light;
              --bg: #fbfaf7;
              --fg: #2f2a26;
              --muted: #7f766c;
              --border: #e6dfd3;
              --accent: #c94a4a;
              --code-bg: #f1ece2;
              --code-fg: #4a3f38;
              --quote-bg: #f5f1e8;
              --table-stripe: #f6f3ec;
              --hl-kw: #b83b3b;
              --hl-str: #9e5d1e;
              --hl-num: #2e7350;
              --hl-com: #988e83;
              --hl-var: #73468c;
              --font-body: "SF Pro Text", "PingFang SC", "Hiragino Sans GB", -apple-system, sans-serif;
              --font-mono: "SF Mono", Menlo, monospace;
              --max-w: 700px;
              --line-h: 1.84;
            }
            """
        case .linear:
            return """
            :root {
              color-scheme: dark;
              --bg: #0e0f12;
              --fg: #e6e8ef;
              --muted: #8a8f9e;
              --border: #232530;
              --accent: #818cf8;
              --code-bg: #161822;
              --code-fg: #d7dae5;
              --quote-bg: #13151e;
              --table-stripe: #13151d;
              --hl-kw: #818cf8;
              --hl-str: #7dd3fc;
              --hl-num: #86efac;
              --hl-com: #63687d;
              --hl-var: #c4b5fd;
              --font-body: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
              --font-mono: "SF Mono", Menlo, Consolas, monospace;
              --max-w: 780px;
              --line-h: 1.7;
            }
            """
        }
    }

    public func previewDocumentHTML(
        bodyHTML: String,
        title: String,
        readingWidth: ReadingWidth = .standard
    ) -> String {
        let initialMaxWidth = readingWidth.cssMaxWidth(for: self)
        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
          <meta charset="UTF-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <title>\(MarkdownParser.escapeHTML(title))</title>
          <style>
            \(previewCSS())
            :root {
              --max-w: \(initialMaxWidth);
            }
            * { box-sizing: border-box; }
            html, body {
              margin: 0;
              padding: 0;
              background: var(--bg);
              color: var(--fg);
              font-family: var(--font-body);
              font-size: 15px;
              line-height: var(--line-h);
              -webkit-font-smoothing: antialiased;
            }
            #content {
              max-width: var(--max-w);
              margin: 0 auto;
              padding: 28px 36px 80px;
              word-wrap: break-word;
            }
            h1, h2, h3, h4, h5, h6 {
              margin: 1.55em 0 0.65em;
              font-weight: 650;
              line-height: 1.3;
              letter-spacing: -0.015em;
              color: var(--fg);
              scroll-margin-top: 20px;
            }
            h1 { font-size: 1.9em; padding-bottom: 0.35em; border-bottom: 1px solid var(--border); margin-top: 0.2em; }
            h2 { font-size: 1.45em; padding-bottom: 0.25em; border-bottom: 1px solid var(--border); }
            h3 { font-size: 1.2em; }
            h4 { font-size: 1.05em; }
            p { margin: 0 0 1em; }
            a { color: var(--accent); text-decoration: none; }
            a:hover { text-decoration: underline; }
            strong { font-weight: 650; }
            del { color: var(--muted); }
            hr { border: none; border-top: 1px solid var(--border); margin: 2em 0; }
            blockquote {
              margin: 1.1em 0;
              padding: 0.65em 1.1em;
              border-left: 3px solid var(--accent);
              background: var(--quote-bg);
              border-radius: 0 8px 8px 0;
              color: var(--muted);
            }
            blockquote p:last-child { margin-bottom: 0; }
            ul, ol { margin: 0 0 1.05em; padding-left: 1.6em; }
            li { margin: 0.32em 0; }
            li > ul, li > ol { margin-top: 0.3em; margin-bottom: 0.3em; }
            ul.task-list { list-style: none; padding-left: 0.2em; }
            li.task-item { list-style: none; }
            li.task-item > .task-row { display: flex; align-items: baseline; gap: 0.5em; }
            li.task-item input[type="checkbox"] { accent-color: var(--accent); transform: translateY(1px); }
            li.task-done > .task-row span { color: var(--muted); text-decoration: line-through; }
            code {
              font-family: var(--font-mono);
              font-size: 0.88em;
              background: var(--code-bg);
              color: var(--code-fg);
              padding: 0.16em 0.42em;
              border-radius: 5px;
            }
            .code-block {
              position: relative;
              margin: 1.15em 0;
              background: var(--code-bg);
              border: 1px solid var(--border);
              border-radius: 10px;
              overflow: hidden;
            }
            .code-actions {
              position: absolute;
              top: 7px;
              right: 10px;
              display: flex;
              align-items: center;
              gap: 6px;
              z-index: 2;
            }
            .code-lang {
              font-family: var(--font-mono);
              font-size: 11px;
              color: var(--muted);
              text-transform: uppercase;
              letter-spacing: 0.04em;
              user-select: none;
            }
            .code-copy-btn {
              appearance: none;
              border: 1px solid var(--border);
              background: var(--bg);
              color: var(--muted);
              font-family: var(--font-body);
              font-size: 11px;
              font-weight: 500;
              line-height: 1;
              padding: 4px 8px;
              border-radius: 5px;
              cursor: pointer;
              opacity: 0;
              transition: opacity 0.15s ease, color 0.15s ease, border-color 0.15s ease;
            }
            .code-block:hover .code-copy-btn,
            .code-copy-btn:focus-visible,
            .code-copy-btn.copied {
              opacity: 1;
            }
            .code-copy-btn:hover {
              color: var(--fg);
              border-color: var(--accent);
            }
            .code-copy-btn.copied {
              color: var(--accent);
              border-color: var(--accent);
            }
            @media print {
              .code-copy-btn { display: none !important; }
            }
            pre {
              margin: 0;
              padding: 14px 16px;
              overflow-x: auto;
              line-height: 1.58;
            }
            pre code {
              background: transparent;
              padding: 0;
              border-radius: 0;
              font-size: 13px;
            }
            .hl-keyword { color: var(--hl-kw); font-weight: 500; }
            .hl-string { color: var(--hl-str); }
            .hl-number { color: var(--hl-num); }
            .hl-comment { color: var(--hl-com); font-style: italic; }
            .hl-var { color: var(--hl-var); }
            .table-wrap { overflow-x: auto; margin: 1.2em 0; }
            table {
              width: 100%;
              border-collapse: collapse;
              font-size: 14px;
            }
            th, td {
              padding: 8px 12px;
              border: 1px solid var(--border);
              text-align: left;
            }
            th {
              background: var(--code-bg);
              font-weight: 600;
            }
            tbody tr:nth-child(even) {
              background: var(--table-stripe);
            }
            img {
              max-width: 100%;
              height: auto;
              border-radius: 8px;
              display: block;
              margin: 1em 0;
            }
            mark.pe-search-hit {
              background: rgba(255, 214, 10, 0.42);
              color: inherit;
              border-radius: 3px;
              padding: 0 1px;
            }
            mark.pe-search-hit.pe-search-active {
              background: var(--accent);
              color: #ffffff;
            }
          </style>
        </head>
        <body>
          <article id="content">\(bodyHTML)</article>
          <script>
            let suppressScrollReportUntil = 0;
            let scrollRafPending = false;
            let lastReportedPreviewLine = 1;
            let peSearchQuery = '';
            let peSearchHits = [];
            let peSearchIndex = -1;

            window.setReadingWidth = function(maxWidthValue) {
              document.documentElement.style.setProperty('--max-w', maxWidthValue);
            };

            function clearSearchMarks() {
              const marks = document.querySelectorAll('mark.pe-search-hit');
              for (const mark of marks) {
                const parent = mark.parentNode;
                if (!parent) continue;
                parent.replaceChild(document.createTextNode(mark.textContent || ''), mark);
                parent.normalize();
              }
              peSearchHits = [];
              peSearchIndex = -1;
            }

            function highlightActiveSearchHit(shouldScroll) {
              for (let i = 0; i < peSearchHits.length; i++) {
                peSearchHits[i].classList.toggle('pe-search-active', i === peSearchIndex);
              }
              if (shouldScroll && peSearchIndex >= 0 && peSearchIndex < peSearchHits.length) {
                suppressScrollReportUntil = Date.now() + 450;
                peSearchHits[peSearchIndex].scrollIntoView({ behavior: 'smooth', block: 'center' });
              }
            }

            window.peSearch = function(query) {
              peSearchQuery = query || '';
              clearSearchMarks();
              if (!peSearchQuery) {
                return { index: 0, count: 0 };
              }
              const root = document.getElementById('content');
              if (!root) return { index: 0, count: 0 };

              const lowerQuery = peSearchQuery.toLowerCase();
              const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
                acceptNode: function(node) {
                  if (!node.nodeValue || !node.nodeValue.trim()) return NodeFilter.FILTER_REJECT;
                  const tag = node.parentElement ? node.parentElement.tagName : '';
                  if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'MARK') return NodeFilter.FILTER_REJECT;
                  return NodeFilter.FILTER_ACCEPT;
                }
              });

              const textNodes = [];
              let current;
              while ((current = walker.nextNode())) {
                textNodes.push(current);
              }

              for (const node of textNodes) {
                const text = node.nodeValue;
                const lowerText = text.toLowerCase();
                let startIndex = 0;
                let matchIndex = lowerText.indexOf(lowerQuery, startIndex);
                if (matchIndex === -1) continue;

                const frag = document.createDocumentFragment();
                while (matchIndex !== -1) {
                  if (matchIndex > startIndex) {
                    frag.appendChild(document.createTextNode(text.slice(startIndex, matchIndex)));
                  }
                  const mark = document.createElement('mark');
                  mark.className = 'pe-search-hit';
                  mark.textContent = text.slice(matchIndex, matchIndex + peSearchQuery.length);
                  frag.appendChild(mark);
                  peSearchHits.push(mark);

                  startIndex = matchIndex + peSearchQuery.length;
                  matchIndex = lowerText.indexOf(lowerQuery, startIndex);
                }
                if (startIndex < text.length) {
                  frag.appendChild(document.createTextNode(text.slice(startIndex)));
                }
                if (node.parentNode) {
                  node.parentNode.replaceChild(frag, node);
                }
              }

              if (peSearchHits.length === 0) {
                return { index: 0, count: 0 };
              }
              peSearchIndex = 0;
              highlightActiveSearchHit(true);
              return { index: peSearchIndex + 1, count: peSearchHits.length };
            };

            window.peSearchNavigate = function(forward) {
              if (peSearchHits.length === 0) {
                return { index: 0, count: 0 };
              }
              if (forward) {
                peSearchIndex = (peSearchIndex + 1) % peSearchHits.length;
              } else {
                peSearchIndex = (peSearchIndex - 1 + peSearchHits.length) % peSearchHits.length;
              }
              highlightActiveSearchHit(true);
              return { index: peSearchIndex + 1, count: peSearchHits.length };
            };

            window.peSearchClear = function() {
              peSearchQuery = '';
              clearSearchMarks();
              return { index: 0, count: 0 };
            };

            window.updateContent = function(html) {
              const el = document.getElementById('content');
              if (el) {
                el.innerHTML = html;
                if (peSearchQuery) {
                  window.peSearch(peSearchQuery);
                }
              }
            };
            window.scrollToLine = function(line) {
              const nodes = document.querySelectorAll('[data-line]');
              if (!nodes.length) return;
              let target = nodes[0];
              for (const n of nodes) {
                const l = parseInt(n.getAttribute('data-line'), 10);
                if (l <= line) target = n;
                else break;
              }
              if (target) {
                suppressScrollReportUntil = Date.now() + 280;
                const top = target.getBoundingClientRect().top + window.scrollY - 24;
                window.scrollTo({ top: Math.max(0, top), behavior: 'auto' });
              }
            };
            window.scrollToHeading = function(id) {
              const el = document.getElementById(id);
              if (el) {
                suppressScrollReportUntil = Date.now() + 450;
                el.scrollIntoView({ behavior: 'smooth', block: 'start' });
              }
            };
            function githubSlug(text) {
              return (text || '')
                .trim()
                .toLowerCase()
                .replace(/[^\\p{L}\\p{N}\\s_-]/gu, '')
                .replace(/\\s+/g, '-');
            }
            window.scrollToAnchor = function(rawFragment) {
              let fragment = (rawFragment || '').replace(/^#/, '');
              try {
                fragment = decodeURIComponent(fragment);
              } catch (_) {}
              fragment = fragment.trim();
              if (!fragment) return false;

              const lineMatch = /^l(\\d+)(?:-l?\\d+)?$/i.exec(fragment);
              if (lineMatch) {
                const lineNum = parseInt(lineMatch[1], 10);
                if (lineNum > 0) {
                  window.scrollToLine(lineNum);
                  return true;
                }
              }

              const byId = document.getElementById(fragment);
              if (byId) {
                suppressScrollReportUntil = Date.now() + 450;
                byId.scrollIntoView({ behavior: 'smooth', block: 'start' });
                return true;
              }

              const targetSlug = githubSlug(fragment);
              const lowerFrag = fragment.toLowerCase();
              const headings = document.querySelectorAll('#content h1, #content h2, #content h3, #content h4, #content h5, #content h6');
              const seen = {};
              for (const h of headings) {
                const base = githubSlug(h.textContent);
                const count = seen[base] || 0;
                seen[base] = count + 1;
                const slug = count === 0 ? base : base + '-' + count;
                if (slug === targetSlug || slug === lowerFrag) {
                  suppressScrollReportUntil = Date.now() + 450;
                  h.scrollIntoView({ behavior: 'smooth', block: 'start' });
                  return true;
                }
              }
              return false;
            };

            document.addEventListener('click', function(event) {
              const copyBtn = event.target.closest('.code-copy-btn');
              if (copyBtn) {
                const block = copyBtn.closest('.code-block');
                const codeEl = block ? block.querySelector('pre code') : null;
                const codeText = codeEl ? (codeEl.textContent || '') : '';
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.copyCode) {
                  window.webkit.messageHandlers.copyCode.postMessage(codeText);
                } else if (navigator.clipboard && navigator.clipboard.writeText) {
                  navigator.clipboard.writeText(codeText).catch(function() {});
                }
                copyBtn.textContent = '已复制';
                copyBtn.classList.add('copied');
                clearTimeout(copyBtn._peCopyTimer);
                copyBtn._peCopyTimer = setTimeout(function() {
                  copyBtn.textContent = '复制';
                  copyBtn.classList.remove('copied');
                }, 1500);
                return;
              }

              const anchorLink = event.target.closest('a[href^="#"]');
              if (anchorLink) {
                const href = anchorLink.getAttribute('href') || '';
                if (href.length > 1 && window.scrollToAnchor(href)) {
                  event.preventDefault();
                }
              }
            });

            function computeTopVisibleLine() {
              const nodes = document.querySelectorAll('[data-line]');
              if (!nodes.length) return 1;
              if (window.scrollY <= 4) {
                return parseInt(nodes[0].getAttribute('data-line'), 10) || 1;
              }
              let best = nodes[0];
              for (const n of nodes) {
                const rect = n.getBoundingClientRect();
                if (rect.top <= 36) {
                  best = n;
                } else {
                  if (best === nodes[0] && rect.top < window.innerHeight * 0.5) {
                    best = n;
                  }
                  break;
                }
              }
              return parseInt(best.getAttribute('data-line'), 10) || 1;
            }

            window.addEventListener('scroll', function() {
              if (Date.now() < suppressScrollReportUntil) return;
              if (scrollRafPending) return;
              scrollRafPending = true;
              window.requestAnimationFrame(function() {
                scrollRafPending = false;
                if (Date.now() < suppressScrollReportUntil) return;
                const line = computeTopVisibleLine();
                if (line !== lastReportedPreviewLine) {
                  lastReportedPreviewLine = line;
                  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.previewScroll) {
                    window.webkit.messageHandlers.previewScroll.postMessage(line);
                  }
                }
              });
            }, { passive: true });
          </script>
        </body>
        </html>
        """
    }
}

public extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b, a: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b, a) = (int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF, 255)
        case 8:
            (r, g, b, a) = (int >> 24 & 0xFF, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b, a) = (128, 128, 128, 255)
        }
        self.init(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
    }
}
