// Optional Vietnamese lyrics provider. The original repository references this module
// but does not include its implementation. Returning null keeps LRCLIB/SimpMusic working.
import type { Lyrics } from "./lyrics";

export async function zingLyrics(
  _title: string,
  _artist: string,
  _duration: number
): Promise<Lyrics | null> {
  return null;
}
