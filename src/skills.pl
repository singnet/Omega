%Gets shell command return, plus the process if time limit is not met, returning timeout_error:
shell(Cmd, Out) :-
    tmp_file_stream(text, TmpFile, TmpInit),
    close(TmpInit),
    open(TmpFile, write, TmpOut, [type(text)]),
    catch(
        setup_call_cleanup(
            process_create(
                path(timeout),
                ['-k', '1s', '5s', 'sh', '-c', Cmd],
                [ stdout(stream(TmpOut)),
                  stderr(stream(TmpOut)),
                  process(P)
                ]
            ),
            (
                process_wait(P, Status),
                close(TmpOut),
                read_file_to_string(TmpFile, Text, [])
            ),
            (
                catch(close(TmpOut), _, true),
                catch(delete_file(TmpFile), _, true)
            )
        ),
        E,
        (
            catch(close(TmpOut), _, true),
            catch(delete_file(TmpFile), _, true),
            throw(E)
        )
    ),
    ( Status = exit(124) -> Out = timeout_error
    ; Status = exit(137) -> Out = timeout_error
    ; Status = killed(_) -> Out = timeout_error
    ; Status = exit(Code), Code =\= 0 ->
        format(string(Header), 'Shell exited with status ~d', [Code]),
        ( Text == "" -> Message = Header
        ; atomics_to_string([Header, Text], "\n", Message)
        ),
        throw(error(shell, Message))
    ; Out = Text
    ).

% A broken string literal can still parse as a shell call with extra arguments.
% Check the top-level call before eval can treat it as a partial application.
read_metta_tool_expression(Text, Code) :-
    sread(Text, Code),
    ( nonvar(Code), Code = [Name|Args], Name == shell, Args \= [_] ->
        throw(error(syntax_error(shell),
                    "shell expects one command argument. Escape double quotes inside the MeTTa string."))
    ; true
    ).

first_char(Str, C) :- sub_string(Str, 0, 1, _, C).

gc(true) :- garbage_collect,
            garbage_collect_atoms,
            trim_stacks.

read_file_tail(Path, MaxChars, Text) :-
    setup_call_cleanup(
        open(Path, read, In, [type(text), encoding(utf8)]),
        (
            seek(In, 0, eof, End),
            Start is max(0, End - MaxChars),
            seek(In, Start, bof, _),
            read_string(In, _, Text)
        ),
        close(In)
    ).
