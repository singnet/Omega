; Regression test for OMEGA-612 / PeTTa#325: importing Omega must not require
; credentials for PeTTa's unused OpenAI client.
!(import! &self ./lib/openai_env.py)
!(py-call (openai_env.unset_openai_credentials))
!(import! &self (library Omega lib_omega))

!(test True True)
