"====================
" Initial Plugins
"====================
" 设置Leader键
let mapleader = ','

set nocompatible

"==========语言支持==========
" 异步语法检查和格式化
let g:ale_linters = {
            \ 'python': ['ruff'],
            \ }
let g:ale_fixers = {
            \ 'python': ['ruff_format'],
            \ 'json': ['prettier'],
            \ }
let s:z_vim_ruff = $HOME . '/.vim/tools/bin/ruff'
if executable(s:z_vim_ruff)
    let g:ale_python_ruff_executable = s:z_vim_ruff
    let g:ale_python_ruff_use_global = 1
    let g:ale_python_ruff_format_executable = s:z_vim_ruff
    let g:ale_python_ruff_format_use_global = 1
endif
" JSON uses Prettier's default style with two-space indentation.
let g:ale_javascript_prettier_options = '--tab-width 2 --no-use-tabs'
let g:ale_fix_on_save = 1
let g:ale_lint_on_enter = 1
let g:ale_lint_on_save = 1
let g:ale_open_list = 1
let g:ale_list_window_size = 5
let g:ale_echo_msg_format = '[%linter%] %s [%severity%]'

function! ZVimALEStatus() abort
    try
        let l:counts = ale#statusline#Count(bufnr(''))
    catch /^Vim\%((\a\+)\)\=:E117/
        return ''
    endtry

    let l:errors = l:counts.error + l:counts.style_error
    let l:warnings = l:counts.warning + l:counts.style_warning
    if l:errors == 0 && l:warnings == 0
        return ''
    endif
    return printf('E:%d W:%d', l:errors, l:warnings)
endfunction

"==========导航与Git==========
" 文件搜索
let g:ctrlp_map = '<Leader>p'
let g:ctrlp_cmd = 'CtrlP'
nnoremap <Leader>f :CtrlPMRU<CR>
let g:ctrlp_custom_ignore = {
            \ 'dir':  '\v[\/]\.(git|hg|svn|rvm)$',
			\ 'file': '\v\.(exe|so|dll|zip|tar|tar.gz)$',
            \ }
set wildignore+=*/tmp/*,*.so,*.swp,*.zip
let g:ctrlp_working_path_mode = 0
let g:ctrlp_match_window = 'bottom,order:ttb,min:1,max:10,results:10'
let g:ctrlp_mruf_max = 250
let g:ctrlp_follow_symlinks = 1

"==========显示增强==========
" 状态栏插件
set laststatus=2
let g:lightline = {
            \ 'colorscheme': 'wombat',
            \ }
let g:lightline.active = {
            \ 'left': [ [ 'mode', 'paste' ],
            \           [ 'readonly', 'filename', 'modified' ],
            \           [ 'ale' ],
            \           [ 'gitbranch' ] ],
            \ }
let g:lightline.component_function = {
            \ 'ale': 'ZVimALEStatus',
            \ 'gitbranch': 'FugitiveStatusline',
            \ }
set noshowmode

filetype plugin indent on

"====================
" General Settings
"====================
" 允许退格键删除任意内容
set backspace=indent,eol,start
" 允许光标跨越边界
set whichwrap+=<,>,h,l
" 自动读取文件内容
set autoread

" 历史记录
set nobackup        " No permanent backup copies
set writebackup     " Recover from failed writes
set swapfile        " Recover from interrupted editing
let &directory = escape($HOME . '/.vim/swap//', ',')
call mkdir($HOME . "/.vim/swap", "p", 0700)
set history=2000    " 最大历史记录
" 打开文件回到之前位置（依据.viminfo）
if has('autocmd')
    augroup z_vim_restore_cursor
        autocmd!
        autocmd BufReadPost * if line("'\"") > 1 && line("'\"") <= line("$")
                    \ | execute "normal! g'\""
                    \ | execute "normal! g`\""
                    \ | execute "normal! zz" | endif
    augroup END
endif

" 创建持久性撤销记录
if has('persistent_undo')
	set undofile
    let &undodir = escape($HOME . '/.vim/undo//', ',')
    call mkdir($HOME . '/.vim/undo', 'p', 0700)
endif

" remember info about open buffers on close
set viminfo='1000,<1000,%
" turn magic on for regular expressions
set magic

if has('clipboard')
    " 支持在Visual模式下，通过C-y复制到系统剪切板
    vnoremap <C-y> "+y
    " 支持在normal模式下，通过C-p粘贴系统剪切板
    nnoremap <C-p> "+p
endif

"====================
" Display Settings
"====================
" 基础设置
syntax enable       " 语法高亮
set number		    " 显示行号
set ruler		    " 显示标尺
set autoindent      " 自动缩进
set smartindent	    " 智能缩进
set linebreak		" 智能折行
set showcmd		    " 显示正在输入指令
set hlsearch	    " 高亮显示搜索结果
set ignorecase	    " 搜索时忽略大小写
set smartcase	    " 智能区分大小写

" 文本格式
set expandtab       " 自动将Tab转换为空格
set tabstop=4		" 制表符空格数
set shiftwidth=4	" normal模式下缩进空格数
set softtabstop=4	" Tab转换的空格数目
set scrolloff=7		" 自动翻页最小距离
set textwidth=0	    " 禁用自动硬折行

" Relative Line Number
set relativenumber number
augroup z_vim_number
    autocmd!
    autocmd FocusLost * set norelativenumber number
    autocmd FocusGained * set relativenumber
    autocmd InsertEnter * set norelativenumber number
    autocmd InsertLeave * set relativenumber
augroup END
function! NumberToggle()
	if(&relativenumber == 1)
		set norelativenumber number
	else
		set relativenumber
	endif
endfunc
nnoremap <C-n> :call NumberToggle()<CR>

" 高亮配色
set cursorline		" 显示光标标线
set cursorcolumn
highlight CursorLine cterm=NONE ctermfg=NONE ctermbg=darkgray
highlight CursorColumn cterm=NONE ctermfg=NONE ctermbg=darkgray
highlight CursorLineNr cterm=NONE ctermfg=lightgreen ctermbg=NONE
" 设置Visual模式下选中区域颜色
highlight Visual cterm=NONE ctermfg=NONE ctermbg=gray

" 设置标记一列的背景颜色和数字一行颜色一致
hi! link SignColumn   LineNr

" 防止错误整行标红导致看不清
highlight clear SpellBad
highlight SpellBad term=standout ctermfg=1 term=underline cterm=underline
highlight clear SpellCap
highlight SpellCap term=underline cterm=underline
highlight clear SpellRare
highlight SpellRare term=underline cterm=underline
highlight clear SpellLocal
highlight SpellLocal term=underline cterm=underline

"====================
" FileEncode Settings
"====================
" 文件编码
set encoding=utf-8
set fileencoding=utf-8
" 自动判断编码时，依次尝试以下编码：
set fileencodings=ucs-bom,utf-8,cp936,gb18030,big5,euc-jp,euc-kr,latin1
set helplang=cn

" Use Unix as the standard file type
set ffs=unix,dos,mac
set ff=unix

" 如遇Unicode值大于255的文本，不必等到空格再折行。
set formatoptions+=m
" 合并两行中文时，不在中间加空格：
set formatoptions+=B

"====================
" Filetype Settings
"====================
" 突出显示 Python 超出第120列的内容及行末空格
highlight OverLength cterm=NONE ctermfg=white ctermbg=darkred
function! s:HighlightPythonOverLength() abort
    if exists('w:z_vim_overlength_match')
        silent! call matchdelete(w:z_vim_overlength_match)
        unlet w:z_vim_overlength_match
    endif
    if &l:filetype ==# 'python'
        let w:z_vim_overlength_match = matchadd('OverLength', '\%>120v.\+\|\s\+$')
    endif
endfunction

" 文件保存时删除句尾空格
let s:trailing_ws_excluded_filetypes = ['markdown', 'gitcommit', 'mail', 'diff']
function! s:DeleteTrailingWS(force) abort
    if !a:force && index(s:trailing_ws_excluded_filetypes, &filetype) >= 0
        return
    endif
    let l:view = winsaveview()
    keeppatterns %s/\s\+$//e
    call winrestview(l:view)
endfunc
augroup z_vim_filetype
    autocmd!
    autocmd FileType,BufWinEnter * call <SID>HighlightPythonOverLength()
    autocmd FileType json setlocal expandtab tabstop=2 shiftwidth=2 softtabstop=2
    autocmd BufWritePre * call <SID>DeleteTrailingWS(0)
augroup END
nnoremap <Leader><Space> :call <SID>DeleteTrailingWS(1)<CR>

"====================
" HotKey Settings
"====================
" 快速进入命令行
nnoremap ; :

" 命令行模式加强
cnoremap <C-j> <Down>
cnoremap <C-k> <Up>
cnoremap <C-a> <Home>
cnoremap <C-e> <End>

" Use sane regexes
nnoremap / /\v
vnoremap / /\v

" Keep search pattern at the center of the screen
nnoremap <silent> n nzz
nnoremap <silent> N Nzz
nnoremap <silent> * *zz
nnoremap <silent> # #zz
nnoremap <silent> g* g*zz

" 选择全部
nnoremap <Leader>sa ggVG
" 选择块
nnoremap <Leader>v V}

" 去掉搜索高亮
noremap <silent> <Leader>/ :noh<CR>

"====================
" Others
"====================
augroup z_vim_reload
    autocmd!
    autocmd BufWritePost .vimrc source % "vimrc文件修改之后自动加载
augroup END

" auto-complete configuration
set completeopt=longest,menu

" 增强模式中的命令行自动完成操作
set wildmenu
set wildignore+=*.o,*~,*.pyc,*.class

" 离开插入模式后自动关闭预览窗口
augroup z_vim_completion
    autocmd!
    autocmd InsertLeave * if pumvisible() == 0 | pclose | endif
augroup END
" 若下拉菜单显示，则映射为前值。<C-y>确认并退出；<C-e>取消并退出。
inoremap <expr> <CR>    pumvisible() ? "\<C-y>" : "\<CR>"
inoremap <expr> <ESC>   pumvisible() ? "\<C-e>" : "\<ESC>"
inoremap <expr> <Down>  pumvisible() ? "\<C-n>" : "\<Down>"
inoremap <expr> <Up>    pumvisible() ? "\<C-p>" : "\<Up>"


"End-of-Config
