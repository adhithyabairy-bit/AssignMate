// ─── Supabase Client Configuration ───────────────────────────────────────────
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';

const SUPABASE_URL = 'https://pgdusecpgobhrfpuskbo.supabase.co';
const SUPABASE_KEY = 'sb_publishable_7fJPiO0hStsCZpHopsZ7hw_EB4aoNM2';

export const supabase = createClient(SUPABASE_URL, SUPABASE_KEY);

// ─── Auth Helpers ─────────────────────────────────────────────────────────────

export async function getUser() {
  const { data: { user } } = await supabase.auth.getUser();
  return user;
}

export async function signOut() {
  await supabase.auth.signOut();
  window.location.href = 'login.html';
}

export async function requireAuth(redirectTo = 'login.html') {
  const user = await getUser();
  if (!user) {
    window.location.href = redirectTo;
    return null;
  }
  return user;
}

// ─── Profile Helpers ──────────────────────────────────────────────────────────

export async function getProfile(userId) {
  const { data, error } = await supabase
    .from('profiles')
    .select('*')
    .eq('id', userId)
    .single();
  if (error && error.code !== 'PGRST116') console.error('getProfile:', error);
  return data;
}

export async function upsertProfile(profile) {
  const { data, error } = await supabase
    .from('profiles')
    .upsert(profile, { onConflict: 'id' })
    .select()
    .single();
  if (error) console.error('upsertProfile:', error);
  return { data, error };
}

// ─── Writers Helpers ──────────────────────────────────────────────────────────

export async function getWriters({ category = null, search = null, sort = 'rating' } = {}) {
  let query = supabase
    .from('writers')
    .select(`*, profiles(full_name, avatar_initials, avatar_gradient, avatar_color)`);

  if (category && category !== 'all') {
    query = query.contains('tags', [category]);
  }
  if (search) {
    query = query.or(`bio.ilike.%${search}%,profiles.full_name.ilike.%${search}%`);
  }
  if (sort === 'rating')      query = query.order('rating', { ascending: false });
  if (sort === 'price_asc')   query = query.order('price', { ascending: true });
  if (sort === 'price_desc')  query = query.order('price', { ascending: false });
  if (sort === 'jobs')        query = query.order('jobs_count', { ascending: false });

  const { data, error } = await query;
  if (error) console.error('getWriters:', error);
  return data || [];
}

export async function getWriter(id) {
  const { data, error } = await supabase
    .from('writers')
    .select(`*, profiles(full_name, avatar_initials, avatar_gradient, avatar_color, phone)`)
    .eq('id', id)
    .single();
  if (error) console.error('getWriter:', error);
  return data;
}

// ─── Postings Helpers ─────────────────────────────────────────────────────────

export async function getPostings(userId) {
  const { data, error } = await supabase
    .from('postings')
    .select('*')
    .eq('user_id', userId)
    .order('created_at', { ascending: false });
  if (error) console.error('getPostings:', error);
  return data || [];
}

export async function createPosting(posting) {
  const { data, error } = await supabase
    .from('postings')
    .insert(posting)
    .select()
    .single();
  if (error) console.error('createPosting:', error);
  return { data, error };
}

export async function updatePosting(id, updates) {
  const { data, error } = await supabase
    .from('postings')
    .update(updates)
    .eq('id', id)
    .select()
    .single();
  if (error) console.error('updatePosting:', error);
  return { data, error };
}

export async function deletePosting(id) {
  const { error } = await supabase
    .from('postings')
    .delete()
    .eq('id', id);
  if (error) console.error('deletePosting:', error);
  return { error };
}
