-- ═══════════════════════════════════════════════════════════
-- AssignMate — Supabase Database Schema
-- Run this ONCE in: Supabase Dashboard → SQL Editor → New query
-- ═══════════════════════════════════════════════════════════

-- 1. PROFILES TABLE (extends Supabase auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name       TEXT,
  phone           TEXT,
  avatar_initials TEXT,
  avatar_gradient TEXT DEFAULT 'from-orange-300 to-orange-100',
  avatar_color    TEXT DEFAULT 'text-orange-600',
  avatar_url      TEXT,
  bio             TEXT,
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

-- 2. WRITERS TABLE (writer profiles/listings)
CREATE TABLE IF NOT EXISTS public.writers (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES public.profiles(id) ON DELETE CASCADE UNIQUE,
  bio         TEXT,
  tags        TEXT[] DEFAULT '{}',
  price       NUMERIC(10,2),
  rating      NUMERIC(2,1) DEFAULT 4.5,
  jobs_count  INTEGER DEFAULT 0,
  badge       TEXT DEFAULT '',
  created_at  TIMESTAMPTZ DEFAULT NOW(),
  updated_at  TIMESTAMPTZ DEFAULT NOW()
);

-- 3. POSTINGS TABLE (service listings by writers)
CREATE TABLE IF NOT EXISTS public.postings (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  title       TEXT NOT NULL,
  category    TEXT NOT NULL DEFAULT 'Writing',
  price       NUMERIC(10,2),
  price_unit  TEXT DEFAULT 'per page',
  status      TEXT DEFAULT 'active' CHECK (status IN ('active','draft','paused')),
  description TEXT,
  created_at  TIMESTAMPTZ DEFAULT NOW(),
  updated_at  TIMESTAMPTZ DEFAULT NOW()
);

-- ─── Row Level Security ────────────────────────────────────

-- Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.writers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.postings ENABLE ROW LEVEL SECURITY;

-- PROFILES: users can read all, but only write their own
CREATE POLICY "Public profiles are viewable by everyone" ON public.profiles FOR SELECT USING (true);
CREATE POLICY "Users can insert their own profile"       ON public.profiles FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "Users can update their own profile"       ON public.profiles FOR UPDATE USING (auth.uid() = id);

-- WRITERS: publicly viewable, only owner can modify
CREATE POLICY "Writers are viewable by everyone"   ON public.writers FOR SELECT USING (true);
CREATE POLICY "Users can create their writer profile" ON public.writers FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update their writer profile" ON public.writers FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Users can delete their writer profile" ON public.writers FOR DELETE USING (auth.uid() = user_id);

-- POSTINGS: publicly viewable active ones, only owner can CRUD
CREATE POLICY "Active postings are viewable by everyone" ON public.postings FOR SELECT USING (status = 'active' OR auth.uid() = user_id);
CREATE POLICY "Users can create their own postings"      ON public.postings FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update their own postings"      ON public.postings FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Users can delete their own postings"      ON public.postings FOR DELETE USING (auth.uid() = user_id);

-- ─── Auto-create profile on signup ────────────────────────
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, avatar_url, updated_at)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)),
    COALESCE(NEW.raw_user_meta_data->>'avatar_url', NEW.raw_user_meta_data->>'picture'),
    NOW()
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ─── RPC Function to calculate & update ratings ───────────
CREATE OR REPLACE FUNCTION public.rate_writer(p_writer_id UUID, p_rating NUMERIC)
RETURNS VOID AS $$
DECLARE
  v_current_rating NUMERIC;
  v_current_jobs INTEGER;
  v_new_rating NUMERIC;
BEGIN
  -- Get the current values
  SELECT rating, jobs_count 
  INTO v_current_rating, v_current_jobs 
  FROM public.writers 
  WHERE id = p_writer_id;

  -- Math stuff: Calculate new weighted average
  v_new_rating := ((v_current_rating * v_current_jobs) + p_rating) / (v_current_jobs + 1);

  -- Update bypassing RLS (since SECURITY DEFINER runs as admin)
  UPDATE public.writers 
  SET rating = v_new_rating, 
      jobs_count = v_current_jobs + 1 
  WHERE id = p_writer_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
