type LogLevel = "info" | "warn" | "error";

export function log(category: string, message: string, level: LogLevel = "info") {
  const prefix = `[Nova:${category}]`;
  if (level === "error") console.error(prefix, message);
  else if (level === "warn") console.warn(prefix, message);
  else console.log(prefix, message);
}

export function crumb(message: string) {
  console.log(`[Nova] ${message}`);
}
