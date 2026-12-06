// Pure Web-Standard PDF, DOCX, and TXT text extractor for Deno / Edge Runtime.
// Zero native binary dependencies: handles uncompressed PDFs, FlateDecode streams,
// ToUnicode Identity-H BFChar/BFRange tables, UTF-16BE hex strings, and DOCX XML.

async function tryInflate(chunk: Uint8Array): Promise<Uint8Array | null> {
  for (const algo of ["deflate", "deflate-raw"] as const) {
    try {
      const ds = new DecompressionStream(algo);
      const writer = ds.writable.getWriter();
      writer.write(new Uint8Array(chunk)).catch(() => {});
      writer.close().catch(() => {});
      const reader = ds.readable.getReader();
      const parts: Uint8Array[] = [];
      let total = 0;
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (value) {
          parts.push(value);
          total += value.length;
          if (total > 2_000_000) break;
        }
      }
      if (total > 0) {
        const out = new Uint8Array(total);
        let offset = 0;
        for (const p of parts) {
          out.set(p, offset);
          offset += p.length;
        }
        return out;
      }
    } catch {
      // Try next algorithm
    }
  }
  return null;
}

function decodeHexToText(hexRaw: string, cmap: Map<string, string>): string {
  const hex = hexRaw.replace(/\s+/g, "").toUpperCase();
  if (!hex) return "";

  if (hex.startsWith("FEFF")) {
    let out = "";
    for (let i = 4; i + 3 < hex.length; i += 4) {
      const code = parseInt(hex.slice(i, i + 4), 16);
      if (code >= 32) out += String.fromCharCode(code);
    }
    return out;
  }

  // Try 4-hex-digit CMap lookup (Identity-H / CID fonts)
  if (cmap.size > 0 && hex.length >= 4 && hex.length % 4 === 0) {
    let mapped = "";
    let hitCount = 0;
    for (let i = 0; i + 3 < hex.length; i += 4) {
      const key = hex.slice(i, i + 4);
      const val = cmap.get(key);
      if (val !== undefined) {
        mapped += val;
        hitCount++;
      } else {
        const code = parseInt(key, 16);
        if (code >= 32 && code <= 126) mapped += String.fromCharCode(code);
      }
    }
    if (hitCount > 0) return mapped;
  }

  // Try 2-hex-digit CMap or ASCII bytes
  let out = "";
  for (let i = 0; i + 1 < hex.length; i += 2) {
    const k2 = hex.slice(i, i + 2);
    if (cmap.has(k2)) {
      out += cmap.get(k2);
    } else {
      const b = parseInt(k2, 16);
      if (b >= 32 && b <= 126) out += String.fromCharCode(b);
    }
  }
  return out;
}

function unescapePdfLiteral(raw: string): string {
  let out = "";
  for (let i = 0; i < raw.length; i++) {
    const ch = raw[i];
    if (ch !== "\\") {
      out += ch;
      continue;
    }
    i++;
    if (i >= raw.length) break;
    const esc = raw[i];
    if (esc === "n") out += "\n";
    else if (esc === "r") out += " ";
    else if (esc === "t") out += " ";
    else if (esc === "(" || esc === ")" || esc === "\\") out += esc;
    else if (/[0-7]/.test(esc)) {
      const oct = raw.slice(i, i + 3).match(/^[0-7]{1,3}/)?.[0] ?? esc;
      const code = parseInt(oct, 8);
      if (code >= 32) out += String.fromCharCode(code);
      i += oct.length - 1;
    } else {
      out += esc;
    }
  }
  return out;
}

function extractCmapMappings(text: string, cmap: Map<string, string>) {
  // Parse beginbfchar ... endbfchar
  const charBlocks = text.matchAll(/beginbfchar([\s\S]*?)endbfchar/g);
  for (const blk of charBlocks) {
    const pairs = blk[1].matchAll(/<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>/g);
    for (const p of pairs) {
      const src = p[1].toUpperCase();
      const dstHex = p[2].toUpperCase();
      let dst = "";
      for (let i = 0; i + 3 < dstHex.length; i += 4) {
        dst += String.fromCharCode(parseInt(dstHex.slice(i, i + 4), 16));
      }
      if (!dst && dstHex.length === 2) {
        dst = String.fromCharCode(parseInt(dstHex, 16));
      }
      if (dst) cmap.set(src, dst);
    }
  }

  // Parse beginbfrange ... endbfrange
  const rangeBlocks = text.matchAll(/beginbfrange([\s\S]*?)endbfrange/g);
  for (const blk of rangeBlocks) {
    const lines = blk[1].split(/\r?\n/);
    for (const line of lines) {
      const m = line.match(/<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>/);
      if (!m) continue;
      const start = parseInt(m[1], 16);
      const end = parseInt(m[2], 16);
      let dstCode = parseInt(m[3], 16);
      const padLen = m[1].length;
      if (end - start <= 256) {
        for (let c = start; c <= end; c++, dstCode++) {
          cmap.set(c.toString(16).toUpperCase().padStart(padLen, "0"), String.fromCharCode(dstCode));
        }
      }
    }
  }
}

function extractTextFromPdfStream(streamText: string, cmap: Map<string, string>): string[] {
  const chunks: string[] = [];
  // Scan BT ... ET text blocks OR literal operators if unbracketed
  const blocks = [...streamText.matchAll(/\bBT\b([\s\S]*?)\bET\b/g)].map((m) => m[1]);
  const targets = blocks.length > 0 ? blocks : [streamText];

  for (const blk of targets) {
    let i = 0;
    while (i < blk.length) {
      const ch = blk[i];
      if (ch === "(") {
        // Balanced literal string
        let depth = 1;
        let j = i + 1;
        while (j < blk.length && depth > 0) {
          if (blk[j] === "\\") {
            j += 2;
            continue;
          }
          if (blk[j] === "(") depth++;
          else if (blk[j] === ")") depth--;
          j++;
        }
        const rawLit = blk.slice(i + 1, Math.max(i + 1, j - 1));
        const decoded = unescapePdfLiteral(rawLit);
        if (decoded) chunks.push(decoded);
        i = j;
      } else if (ch === "<" && blk[i + 1] !== "<") {
        const end = blk.indexOf(">", i + 1);
        if (end > i) {
          const decoded = decodeHexToText(blk.slice(i + 1, end), cmap);
          if (decoded) chunks.push(decoded);
          i = end + 1;
        } else {
          i++;
        }
      } else {
        if (
          (blk.startsWith("Tj", i) || blk.startsWith("TJ", i) || blk.startsWith("Td", i) || blk.startsWith("TD", i) || blk.startsWith("T*", i))
        ) {
          chunks.push(" ");
        }
        i++;
      }
    }
    chunks.push("\n");
  }
  return chunks;
}

async function extractPdfBytes(bytes: Uint8Array): Promise<string> {
  const latin1 = new TextDecoder("latin1").decode(bytes);
  const decodedStreams: string[] = [];
  const cmap = new Map<string, string>();

  // Locate stream ... endstream spans by raw ASCII search
  let searchIdx = 0;
  while (searchIdx < latin1.length) {
    const sIdx = latin1.indexOf("stream", searchIdx);
    if (sIdx === -1) break;
    let dataStart = sIdx + 6;
    if (latin1[dataStart] === "\r" && latin1[dataStart + 1] === "\n") dataStart += 2;
    else if (latin1[dataStart] === "\n" || latin1[dataStart] === "\r") dataStart += 1;
    else {
      searchIdx = sIdx + 6;
      continue;
    }

    const eIdx = latin1.indexOf("endstream", dataStart);
    if (eIdx === -1) break;
    let dataEnd = eIdx;
    while (dataEnd > dataStart && (latin1[dataEnd - 1] === "\n" || latin1[dataEnd - 1] === "\r")) {
      dataEnd--;
    }

    const rawSlice = bytes.subarray(dataStart, dataEnd);
    const inflated = await tryInflate(rawSlice);
    const streamStr = inflated
      ? new TextDecoder("latin1").decode(inflated)
      : latin1.slice(dataStart, dataEnd);

    if (streamStr.includes("beginbfchar") || streamStr.includes("beginbfrange")) {
      extractCmapMappings(streamStr, cmap);
    }
    if (streamStr.includes("BT") || streamStr.includes("Tj") || streamStr.includes("TJ")) {
      decodedStreams.push(streamStr);
    }
    searchIdx = eIdx + 9;
  }

  // Extract CMaps before running text decode
  const textParts: string[] = [];
  for (const st of decodedStreams) {
    textParts.push(...extractTextFromPdfStream(st, cmap));
  }

  let combined = textParts.join("").replace(/[ \t]+/g, " ").replace(/\n{3,}/g, "\n\n").trim();

  // Fallback for plain/unstreamed PDF text
  if (combined.length < 30) {
    const rawRuns = latin1.match(/[A-Za-z0-9@._+#/-]{3,}(?: [A-Za-z0-9@._+#/-]+)*/g) ?? [];
    const filtered = rawRuns.filter((r) => !/^(obj|endobj|stream|endstream|xref|trailer|startxref|FlateDecode|Type|Page|Font)$/.test(r));
    if (filtered.length > 0) {
      combined = filtered.slice(0, 400).join(" ").trim();
    }
  }
  return combined;
}

async function extractDocxBytes(bytes: Uint8Array): Promise<string> {
  // Scan ZIP local file headers: PK\x03\x04
  const decoder = new TextDecoder("utf-8", { fatal: false });
  let i = 0;
  while (i + 30 < bytes.length) {
    if (bytes[i] === 0x50 && bytes[i + 1] === 0x4b && bytes[i + 2] === 0x03 && bytes[i + 3] === 0x04) {
      const compression = bytes[i + 8] | (bytes[i + 9] << 8);
      const compSize = bytes[i + 18] | (bytes[i + 19] << 8) | (bytes[i + 20] << 16) | (bytes[i + 21] << 24);
      const nameLen = bytes[i + 26] | (bytes[i + 27] << 8);
      const extraLen = bytes[i + 28] | (bytes[i + 29] << 8);
      const nameStart = i + 30;
      const nameEnd = nameStart + nameLen;
      const dataStart = nameEnd + extraLen;
      const fileName = decoder.decode(bytes.subarray(nameStart, nameEnd));

      if (fileName === "word/document.xml" && compSize > 0 && dataStart + compSize <= bytes.length) {
        const slice = bytes.subarray(dataStart, dataStart + compSize);
        let xmlText = "";
        if (compression === 0) {
          xmlText = decoder.decode(slice);
        } else if (compression === 8) {
          const inf = await tryInflate(slice);
          if (inf) xmlText = decoder.decode(inf);
        }
        if (xmlText) {
          return xmlText
            .replace(/<\/w:p>/g, "\n")
            .replace(/<w:br[^>]*\/>/g, "\n")
            .replace(/<\/w:tr>/g, "\n")
            .replace(/<w:tab[^>]*\/>/g, " ")
            .replace(/<[^>]+>/g, "")
            .replace(/&amp;/g, "&")
            .replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">")
            .replace(/&quot;/g, '"')
            .replace(/&apos;/g, "'")
            .replace(/[ \t]+/g, " ")
            .replace(/\n{3,}/g, "\n\n")
            .trim();
        }
      }
      i = compSize > 0 ? dataStart + compSize : i + 1;
    } else {
      i++;
    }
  }
  return "";
}

export async function extractTextFromResumeBytes(bytes: Uint8Array, fileName = ""): Promise<string> {
  const lower = fileName.toLowerCase();
  const isPdf = lower.endsWith(".pdf") || (bytes.length >= 4 && bytes[0] === 0x25 && bytes[1] === 0x50 && bytes[2] === 0x44 && bytes[3] === 0x46);
  const isZipDocx = lower.endsWith(".docx") || (bytes.length >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04);

  if (isPdf) {
    return extractPdfBytes(bytes);
  }
  if (isZipDocx) {
    return extractDocxBytes(bytes);
  }
  return new TextDecoder("utf-8", { fatal: false }).decode(bytes).replace(/\u0000/g, "").trim();
}

export function escapeRegex(term: string): string {
  return term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export function matchSkillTerm(corpus: string, term: string): boolean {
  const cleaned = term.trim().toLowerCase();
  if (!cleaned) return false;
  const rx = new RegExp(`(?<![a-z0-9_+#.])${escapeRegex(cleaned)}(?![a-z0-9_+#.])`, "i");
  return rx.test(corpus);
}
