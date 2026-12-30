CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT NOT NULL UNIQUE COLLATE NOCASE,
  salt TEXT NOT NULL,
  hash TEXT NOT NULL,
  hash_algo TEXT NOT NULL DEFAULT 'pbkdf2_sha256_100000',
  data TEXT NOT NULL DEFAULT '{}',
  updated_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL DEFAULT 0,
  clan_tag TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS sessions (
  token TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL,
  used_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_used_at ON sessions(used_at);

-- Keep servers table index-free beyond PRIMARY KEY to minimize D1 write amplification (4 rooms = ~34.5k writes/day vs 100k free cap)
CREATE TABLE IF NOT EXISTS servers (
  id TEXT PRIMARY KEY,
  payload TEXT NOT NULL,
  seen_at REAL NOT NULL
);

CREATE TABLE IF NOT EXISTS rate_limits (
  ip_key TEXT PRIMARY KEY,
  stamps TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS leaderboard (
  user_id INTEGER PRIMARY KEY,
  username TEXT NOT NULL,
  level INTEGER NOT NULL DEFAULT 1,
  prestige INTEGER NOT NULL DEFAULT 0,
  xp INTEGER NOT NULL DEFAULT 0,
  kills INTEGER NOT NULL DEFAULT 0,
  deaths INTEGER NOT NULL DEFAULT 0,
  assists INTEGER NOT NULL DEFAULT 0,
  headshots INTEGER NOT NULL DEFAULT 0,
  wins INTEGER NOT NULL DEFAULT 0,
  matches INTEGER NOT NULL DEFAULT 0,
  longest_shot_m REAL NOT NULL DEFAULT 0,
  best_chain INTEGER NOT NULL DEFAULT 0,
  is_unlock_all INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL DEFAULT 0,
  clan_tag TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_lb_kills ON leaderboard(kills DESC, headshots DESC);
CREATE INDEX IF NOT EXISTS idx_lb_xp ON leaderboard(is_unlock_all, prestige DESC, xp DESC, kills DESC);
CREATE INDEX IF NOT EXISTS idx_lb_wins ON leaderboard(wins DESC, kills DESC);
CREATE INDEX IF NOT EXISTS idx_lb_shot ON leaderboard(longest_shot_m DESC, kills DESC);

CREATE TABLE IF NOT EXISTS match_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  played_at INTEGER NOT NULL,
  mode TEXT NOT NULL,
  map_id TEXT NOT NULL,
  winner TEXT NOT NULL DEFAULT '',
  duration_s INTEGER NOT NULL DEFAULT 0,
  server_id TEXT NOT NULL DEFAULT '',
  players_json TEXT NOT NULL DEFAULT '[]'
);
CREATE INDEX IF NOT EXISTS idx_matches_played_at ON match_history(played_at DESC);

CREATE TABLE IF NOT EXISTS crash_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  created_at INTEGER NOT NULL,
  source TEXT NOT NULL,
  version TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT '',
  gpu TEXT NOT NULL DEFAULT '',
  username TEXT NOT NULL DEFAULT '',
  error TEXT NOT NULL,
  trace TEXT NOT NULL DEFAULT '',
  extra TEXT NOT NULL DEFAULT '{}'
);
CREATE INDEX IF NOT EXISTS idx_crashes_created_at ON crash_reports(created_at DESC);

CREATE TABLE IF NOT EXISTS friends (
  user_id INTEGER NOT NULL,
  friend_id INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, friend_id)
);
CREATE INDEX IF NOT EXISTS idx_friends_friend_id ON friends(friend_id);

CREATE TABLE IF NOT EXISTS friend_requests (
  from_user_id INTEGER NOT NULL,
  to_user_id INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (from_user_id, to_user_id)
);
CREATE INDEX IF NOT EXISTS idx_friend_requests_to ON friend_requests(to_user_id);
