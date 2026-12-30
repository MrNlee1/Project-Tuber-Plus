CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE TABLE users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text NOT NULL,
  password_hash text NOT NULL,
  personalization boolean NOT NULL DEFAULT true,
  save_history boolean NOT NULL DEFAULT true,
  reco_reset_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX users_email_uq ON users (lower(email));

CREATE TABLE channels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  handle text NOT NULL,
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX channels_handle_uq ON channels (lower(handle));

CREATE TABLE refresh_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  family_id uuid NOT NULL,
  token_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  used_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_family_ix ON refresh_tokens (family_id);
CREATE INDEX refresh_user_ix ON refresh_tokens (user_id);

CREATE TABLE categories (slug text PRIMARY KEY, name text NOT NULL, sort int NOT NULL);
INSERT INTO categories VALUES
 ('music','Âm nhạc',1),('tech','Công nghệ',2),('education','Giáo dục',3),('entertainment','Giải trí',4),
 ('gaming','Trò chơi',5),('sports','Thể thao',6),('travel','Du lịch',7),('food','Ẩm thực',8),
 ('film','Phim & hoạt hình',9),('news','Tin tức',10),('life','Đời sống',11),('other','Khác',99);

CREATE TABLE videos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  channel_id uuid NOT NULL REFERENCES channels(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text NOT NULL DEFAULT '',
  category text NOT NULL REFERENCES categories(slug),
  tags text[] NOT NULL DEFAULT '{}',
  kind text NOT NULL DEFAULT 'video' CHECK (kind IN ('video','short')),
  status text NOT NULL DEFAULT 'processing' CHECK (status IN ('processing','ready','failed')),
  visibility text NOT NULL DEFAULT 'public' CHECK (visibility IN ('public','unlisted','private')),
  rights_basis text NOT NULL CHECK (rights_basis IN ('own','licensed','cc','public_domain')),
  rights_note text NOT NULL DEFAULT '',
  rights_confirmed_at timestamptz NOT NULL,
  duration_s double precision,
  width int, height int,
  renditions jsonb NOT NULL DEFAULT '[]',
  error text,
  view_count bigint NOT NULL DEFAULT 0,
  like_count bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  search tsvector,
  search_text text
);
CREATE INDEX videos_feed_ix ON videos (published_at DESC) WHERE status='ready' AND visibility='public';
CREATE INDEX videos_channel_ix ON videos (channel_id, created_at DESC);
CREATE INDEX videos_search_ix ON videos USING gin (search);
CREATE INDEX videos_trgm_ix ON videos USING gin (search_text gin_trgm_ops);
CREATE INDEX videos_tags_ix ON videos USING gin (tags);

CREATE FUNCTION videos_search_trg() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE cn text;
BEGIN
  SELECT name INTO cn FROM channels WHERE id = NEW.channel_id;
  NEW.search := setweight(to_tsvector('simple', unaccent(lower(NEW.title))),'A')
    || setweight(to_tsvector('simple', unaccent(lower(array_to_string(NEW.tags,' ')||' '||coalesce(cn,'')))),'B')
    || setweight(to_tsvector('simple', unaccent(lower(left(NEW.description,5000)))),'C');
  NEW.search_text := unaccent(lower(NEW.title||' '||array_to_string(NEW.tags,' ')||' '||coalesce(cn,'')));
  RETURN NEW;
END $$;
CREATE TRIGGER videos_search_biu BEFORE INSERT OR UPDATE OF title,description,tags,channel_id
  ON videos FOR EACH ROW EXECUTE FUNCTION videos_search_trg();

CREATE TABLE subtitles (
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  lang text NOT NULL, label text NOT NULL,
  PRIMARY KEY (video_id, lang)
);
CREATE TABLE subscriptions (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  channel_id uuid NOT NULL REFERENCES channels(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, channel_id)
);
CREATE INDEX subs_channel_ix ON subscriptions (channel_id);
CREATE TABLE likes (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, video_id)
);
CREATE INDEX likes_video_ix ON likes (video_id);
CREATE TABLE comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX comments_video_ix ON comments (video_id, created_at DESC);
CREATE TABLE playlists (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title text NOT NULL,
  visibility text NOT NULL DEFAULT 'private' CHECK (visibility IN ('public','private')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX playlists_user_ix ON playlists (user_id, updated_at DESC);
CREATE TABLE playlist_items (
  playlist_id uuid NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  position bigint GENERATED ALWAYS AS IDENTITY,
  PRIMARY KEY (playlist_id, video_id)
);
CREATE TABLE watch_history (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  position_s double precision NOT NULL DEFAULT 0,
  watched_s double precision NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, video_id)
);
CREATE INDEX history_user_ix ON watch_history (user_id, updated_at DESC);
CREATE TABLE view_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  viewer_key text NOT NULL,
  watched_s double precision NOT NULL DEFAULT 0,
  counted_at timestamptz,
  started_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX view_sessions_dedupe_ix ON view_sessions (video_id, viewer_key, counted_at);
CREATE TABLE interests (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  category text NOT NULL REFERENCES categories(slug),
  PRIMARY KEY (user_id, category)
);
CREATE TABLE notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type text NOT NULL,
  video_id uuid REFERENCES videos(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz
);
CREATE INDEX notifications_user_ix ON notifications (user_id, created_at DESC);
CREATE TABLE reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  video_id uuid NOT NULL REFERENCES videos(id) ON DELETE CASCADE,
  reporter_id uuid REFERENCES users(id) ON DELETE SET NULL,
  reason text NOT NULL CHECK (reason IN ('copyright','illegal','spam','other')),
  detail text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now()
);
