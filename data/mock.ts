// Shared track shape used by the lyrics module and the migrated player UI.
export type Track = {
  id: string;
  title: string;
  artist: string;
  album?: string;
  duration?: number;
  thumb?: string;
};
