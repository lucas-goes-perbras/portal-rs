-- ============================================================
-- MURAL DOS GESTORES: os marcos da "Minha história" viram posts que todos
-- os gestores veem, com "gostei" e comentários.
-- Rode no SQL Editor do Supabase DEPOIS de trajetoria_schema.sql e
-- trajetoria_fotos.sql. Pode rodar de novo sem problema.
--
-- Regras:
--   - Todo marco NOVO entra no mural automaticamente (compartilhado = true).
--     Os marcos que já existiam continuam só na trajetória da pessoa
--     (veja o bloco opcional no fim pra publicar os antigos também).
--   - O gestor pode tirar um marco do mural desmarcando a caixa no marco.
--   - Só gestores curtem e comentam. O RH/admin vê o mural e modera:
--     apaga comentários e pode tirar um post do mural.
--   - Quem comentou apaga o próprio comentário; o dono do post também
--     pode apagar comentários no post dele.
--   - Gestor desligado (sem login de gestor) some do mural.
-- ============================================================

-- 1) Marco compartilhado no mural -------------------------------------
-- Os que já existem ficam false; daqui pra frente o padrão é true.
alter table public.trajetoria_marcos add column if not exists compartilhado boolean not null default false;
alter table public.trajetoria_marcos alter column compartilhado set default true;

-- 2) Ajudantes (security definer: enxergam além do RLS de quem chama) ---
create or replace function public.is_gestor() returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'gestor' and pessoa_id is not null);
$$;

create or replace function public.mural_marco_visivel(p_marco uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.trajetoria_marcos where id = p_marco and compartilhado);
$$;

create or replace function public.mural_dono_do_marco(p_marco uuid) returns uuid
  language sql stable security definer set search_path = public as $$
  select pessoa_id from public.trajetoria_marcos where id = p_marco;
$$;

-- 3) Curtidas ("gostei") ----------------------------------------------
create table if not exists public.mural_curtidas (
  marco_id uuid not null references public.trajetoria_marcos(id) on delete cascade,
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (marco_id, pessoa_id)
);
alter table public.mural_curtidas enable row level security;

drop policy if exists "Gestor vê as próprias curtidas" on public.mural_curtidas;
create policy "Gestor vê as próprias curtidas" on public.mural_curtidas
  for select to authenticated using (pessoa_id = my_pessoa_id());

drop policy if exists "Gestor curte" on public.mural_curtidas;
create policy "Gestor curte" on public.mural_curtidas
  for insert to authenticated
  with check (pessoa_id = my_pessoa_id() and is_gestor() and mural_marco_visivel(marco_id));

drop policy if exists "Gestor descurte" on public.mural_curtidas;
create policy "Gestor descurte" on public.mural_curtidas
  for delete to authenticated using (pessoa_id = my_pessoa_id());

-- 4) Comentários --------------------------------------------------------
create table if not exists public.mural_comentarios (
  id uuid primary key default gen_random_uuid(),
  marco_id uuid not null references public.trajetoria_marcos(id) on delete cascade,
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  texto text not null check (char_length(btrim(texto)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists mural_comentarios_marco_idx on public.mural_comentarios (marco_id, created_at);
alter table public.mural_comentarios enable row level security;

drop policy if exists "Gestor comenta" on public.mural_comentarios;
create policy "Gestor comenta" on public.mural_comentarios
  for insert to authenticated
  with check (pessoa_id = my_pessoa_id() and is_gestor() and mural_marco_visivel(marco_id));

drop policy if exists "Apaga comentário: autor, dono do post ou admin" on public.mural_comentarios;
create policy "Apaga comentário: autor, dono do post ou admin" on public.mural_comentarios
  for delete to authenticated
  using (pessoa_id = my_pessoa_id() or mural_dono_do_marco(marco_id) = my_pessoa_id() or is_admin());

-- (A leitura dos comentários é pela função mural_comentarios_de, abaixo.)

-- 5) Feed do mural ------------------------------------------------------
create or replace function public.mural_feed(p_limite int default 30, p_antes timestamptz default null)
returns table (
  id uuid, pessoa_id uuid, autor text, autor_foto text, data date, titulo text, descricao text,
  fotos text[], created_at timestamptz, curtidas int, curti boolean, comentarios int, meu boolean
)
language sql stable security definer set search_path = public as $$
  select m.id, m.pessoa_id, p.gestor_nome, p.foto_url, m.data, m.titulo, m.descricao,
         case when cardinality(m.fotos) > 0 then m.fotos
              when m.foto_url is not null then array[m.foto_url] else '{}'::text[] end,
         m.created_at,
         (select count(*) from mural_curtidas c where c.marco_id = m.id)::int,
         exists (select 1 from mural_curtidas c where c.marco_id = m.id and c.pessoa_id = my_pessoa_id()),
         (select count(*) from mural_comentarios c where c.marco_id = m.id)::int,
         m.pessoa_id = my_pessoa_id()
    from trajetoria_marcos m
    join lateral (select gestor_nome, foto_url from profiles
                   where pessoa_id = m.pessoa_id and role = 'gestor' limit 1) p on true
   where m.compartilhado
     and (is_gestor() or is_admin())
     and (p_antes is null or m.created_at < p_antes)
   order by m.created_at desc
   limit least(greatest(coalesce(p_limite, 30), 1), 100);
$$;

create or replace function public.mural_comentarios_de(p_marco uuid)
returns table (id uuid, pessoa_id uuid, autor text, autor_foto text, texto text, created_at timestamptz, pode_apagar boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.pessoa_id, coalesce(p.gestor_nome, pe.nome), p.foto_url, c.texto, c.created_at,
         (c.pessoa_id = my_pessoa_id() or m.pessoa_id = my_pessoa_id() or is_admin())
    from mural_comentarios c
    join trajetoria_marcos m on m.id = c.marco_id and m.compartilhado
    join pessoas pe on pe.id = c.pessoa_id
    left join lateral (select gestor_nome, foto_url from profiles
                        where pessoa_id = c.pessoa_id and role = 'gestor' limit 1) p on true
   where c.marco_id = p_marco
     and (is_gestor() or is_admin())
   order by c.created_at;
$$;

revoke execute on function public.mural_feed(int, timestamptz) from public, anon;
revoke execute on function public.mural_comentarios_de(uuid) from public, anon;
grant execute on function public.mural_feed(int, timestamptz) to authenticated;
grant execute on function public.mural_comentarios_de(uuid) to authenticated;

notify pgrst, 'reload schema';

-- ------------------------------------------------------------
-- OPCIONAL: publicar no mural também os marcos que já existiam.
-- Só rode se os gestores forem avisados antes (eles escreveram achando
-- que só eles e o RH iam ver).
-- update public.trajetoria_marcos set compartilhado = true where not compartilhado;
-- ------------------------------------------------------------
