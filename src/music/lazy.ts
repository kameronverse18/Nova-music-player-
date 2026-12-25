// Lazy bridge used by lyrics.ts to avoid loading the full YouTube module at app startup.
export const musicSupported = true;

export function ytmusic() {
  return require("./ytmusic") as typeof import("./ytmusic");
}
