" Plugins
call plug#begin()
	Plug 'tpope/vim-sensible'
	Plug 'catppuccin/vim', { 'as': 'catppuccin' }
	if has('nvim')
		Plug 'nvim-treesitter/nvim-treesitter', { 'do': ':TSUpdate' }
	endif
	Plug 'daltonmenezes/aura-theme', { 'rtp': 'packages/neovim' }
	Plug 'preservim/nerdtree'
	Plug 'preservim/nerdcommenter'
	Plug 'davidhalter/jedi-vim'
	Plug 'kien/ctrlp.vim'
	Plug 'mileszs/ack.vim'
call plug#end()

silent! colorscheme aura-dark
set number
set showmatch
syntax on
imap jj <Esc>

""" KEYBINDS
" Tree Toggle
set <A-1>=<M-1>
nmap <A-1> :NERDTreeToggle<CR>
"Commenting
map <C-_> <Plug>NERDCommenterToggle

" Autocomplete
let jedi#show_call_signatures = 0
let jedi#documentation_command = ""
autocmd FileType python setlocal completeopt-=preview

" Jump to definition
set mouse=a
let g:jedi#goto_command = "<C-LeftMouse>"
map <C-b> <C-LeftMouse>
" Go-to definition using Ctrl+click
let g:jedi#use_tabs_not_buffers = 1
nnoremap J :tabp<CR>
nnoremap K :tabn<CR>
" Jump to previous location using Alt + minus
set <A-->=^[-
noremap <A--> <C-O>
set <A-_>=^[_
noremap <A-_> <C-I>

" Fuzzy search
let g:ctrlp_map='<C-O>'
let g:ctrlp_cmd='CtrlPMixed'
set <A-F>=<M-f>
nnoremap <A-F> :Ack! -S --python

" Edit vimr configuration file
nnoremap confe :e $MYVIMRC<CR>
" Reload vims configuration file
nnoremap confr :source $MYVIMRC<CR>


