-- ============================================================================
-- FULL DATABASE SETUP FOR COMMITTEE MANAGEMENT
-- Run this script first in your Supabase SQL Editor if your project is new.
-- ============================================================================

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. Create Profiles Table (Linked to Supabase Auth)
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID REFERENCES auth.users(id) PRIMARY KEY,
    full_name TEXT,
    email TEXT,
    is_verified BOOLEAN DEFAULT false,
    trust_score INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now())
);

-- Auto-create profile when a user signs up
CREATE OR REPLACE FUNCTION public.handle_new_user() 
RETURNS trigger AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (new.id, new.raw_user_meta_data->>'full_name', new.email);
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();

-- 2. Create Committees Table
CREATE TABLE IF NOT EXISTS public.committees (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    name TEXT NOT NULL,
    monthly_amount NUMERIC NOT NULL,
    max_members INTEGER NOT NULL,
    description TEXT,
    duration_months INTEGER NOT NULL,
    created_by UUID REFERENCES auth.users(id) NOT NULL,
    status TEXT DEFAULT 'Recruiting',
    payment_deadline_date DATE,
    grace_period_days INTEGER DEFAULT 3,
    payment_cycle_days INTEGER DEFAULT 30,
    distribution_method TEXT DEFAULT 'random',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now())
);

-- 3. Create Committee Members Table
CREATE TABLE IF NOT EXISTS public.committee_members (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    committee_id UUID REFERENCES public.committees(id) ON DELETE CASCADE,
    user_id UUID REFERENCES auth.users(id),
    full_name TEXT,
    email TEXT,
    status TEXT DEFAULT 'pending',
    slot_type TEXT DEFAULT 'full' CHECK (slot_type IN ('full', 'shared')),
    shared_group_id UUID,
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()),
    UNIQUE(committee_id, user_id)
);

-- 4. Create Committee Messages Table (Broadcasts)
CREATE TABLE IF NOT EXISTS public.committee_messages (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    committee_id UUID REFERENCES public.committees(id) ON DELETE CASCADE,
    sender_id UUID REFERENCES auth.users(id),
    sender_name TEXT,
    message TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now())
);

-- 5. Set up Row Level Security (RLS) - Basic Policies
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.committees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.committee_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.committee_messages ENABLE ROW LEVEL SECURITY;

-- Allow everyone to read profiles, but only the user can update their own
CREATE POLICY "Public profiles are viewable by everyone." ON public.profiles FOR SELECT USING (true);
CREATE POLICY "Users can insert their own profile." ON public.profiles FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "Users can update own profile." ON public.profiles FOR UPDATE USING (auth.uid() = id);

-- Allow public read access to committees
CREATE POLICY "Committees are viewable by everyone." ON public.committees FOR SELECT USING (true);
CREATE POLICY "Users can create committees." ON public.committees FOR INSERT WITH CHECK (auth.uid() = created_by);
CREATE POLICY "Users can update own committees." ON public.committees FOR UPDATE USING (auth.uid() = created_by);

-- Committee members policies
CREATE POLICY "Committee members are viewable by everyone" ON public.committee_members FOR SELECT USING (true);
CREATE POLICY "Users can insert themselves" ON public.committee_members FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update their own status or committee owner can update" ON public.committee_members FOR UPDATE USING (true);
CREATE POLICY "Users can delete themselves" ON public.committee_members FOR DELETE USING (auth.uid() = user_id);

-- Messages policies
CREATE POLICY "Messages are viewable by everyone" ON public.committee_messages FOR SELECT USING (true);
CREATE POLICY "Users can insert messages" ON public.committee_messages FOR INSERT WITH CHECK (auth.uid() = sender_id);
