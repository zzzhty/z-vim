let g:ale_linters_explicit = 1
let g:ale_lint_on_text_changed = 'never'
let g:ale_lint_on_enter = 0
let g:ale_lint_on_save = 0
function! WaitForFix() abort
    let l:counter = 0
    while !empty(get(g:, 'ale_fix_buffer_data', {})) && l:counter < 500
        sleep 20m
        let l:counter += 1
    endwhile
    call assert_true(empty(get(g:, 'ale_fix_buffer_data', {})), 'ALE fix did not finish')
endfunction
execute 'edit ' . fnameescape($HOME . '/test.json')
call assert_equal('json', &filetype)
call assert_equal([2, 2, 2, 1], [&l:tabstop, &l:shiftwidth, &l:softtabstop, &l:expandtab])
call assert_equal([4, 4, 4], [&g:tabstop, &g:shiftwidth, &g:softtabstop])
let original = ['{"b":"中文","a":[true,3]}']
call setline(1, original)
write
call WaitForFix()
let expected = ['{ "b": "中文", "a": [true, 3] }']
call assert_equal(expected, getline(1,'$'), 'format on save')
call assert_equal(expected, readfile(expand('%:p')), 'formatted file')
let long_value = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz'
call setline(1, ['{"b":"中文","a":[true,3],"long":"' . long_value . '"}'])
ALEFix
call WaitForFix()
let wrapped = ['{', '  "b": "中文",', '  "a": [true, 3],', '  "long": "' . long_value . '"', '}']
call assert_equal(wrapped, getline(1,'$'), 'manual format with wrapping')
call setline(1, ['{"broken":', '}'])
if line('$') > 2
    3,$delete _
endif
let invalid = getline(1,'$')
write
call WaitForFix()
call assert_equal(invalid, getline(1,'$'), 'invalid JSON in buffer')
call assert_equal(invalid, readfile(expand('%:p')), 'invalid JSON on disk')
call assert_equal(['ruff_format'], g:ale_fixers.python)
call assert_equal(['ruff'], g:ale_linters.python)
call assert_equal(5, len(glob($HOME . '/.vim/pack/z-vim/start/*', 1, 1)))
call assert_true(isdirectory($HOME . '/.vim/undo'))
call assert_true(isdirectory($HOME . '/.vim/swap'))
call assert_equal(1, &undofile)
call assert_equal(1, &swapfile)
call assert_equal(1, filereadable(undofile($HOME . '/test.json')), 'persistent undo written')

enew!
execute 'file ' . fnameescape($HOME . '/check.py')
setfiletype python
call assert_equal([4, 4, 4, 1], [&l:tabstop, &l:shiftwidth, &l:softtabstop, &l:expandtab])
let python_buffer = bufnr('%')
call assert_equal(['\%>120v.\+\|\s\+$'], map(filter(getmatches(), 'v:val.group ==# "OverLength"'), 'v:val.pattern'))
enew!
setfiletype text
call assert_equal([], filter(getmatches(), 'v:val.group ==# "OverLength"'))
execute 'buffer ' . python_buffer
call assert_equal(1, len(filter(getmatches(), 'v:val.group ==# "OverLength"')))
if !empty(v:errors)
    call writefile(v:errors, $HOME . '/errors')
    cquit
endif
qall!
