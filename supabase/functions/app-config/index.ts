import { loadConfig } from '../_shared/config.ts';
import { anonClient } from '../_shared/supabase.ts';
import { createAppConfigHandler } from './handler.ts';

const config = loadConfig((k) => Deno.env.get(k));
Deno.serve(createAppConfigHandler(config, anonClient(config)));
