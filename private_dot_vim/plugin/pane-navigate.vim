" ==============================================================================
" Pane Navigation: one key through editor windows and tmux or Herdr panes
" ==============================================================================
" Shared by Vim (which loads ~/.vim/plugin itself), Neovim and LunarVim (both source this file from their config and
" then call PaneNavigateMap(), after their own keymaps).
" Cheatsheet: "Moving Between Panes (and Where It Can Trip You)".
"
" Ctrl+h/j/k/l and Ctrl+Alt+arrows move to the editor window that way. At the editor's edge they carry on into the
" next tmux or Herdr pane: `tmux select-pane`, which wraps at the edge of the window, or ~/.local/bin/herdr-navigate
" --panes-only, which wraps the same way. Outside tmux and Herdr they stop at the edge, as before.
" Coming back is the multiplexer's job: tmux.conf and Herdr's config send Ctrl+Alt+arrows to a pane that runs an
" editor (tmux's is_editor, herdr-navigate) and move the pane otherwise. They never take Ctrl+h/j/k/l, which stay
" with the program in the pane (zsh's Ctrl+l clears the screen, fzf and Claude Code use Ctrl+j and Ctrl+k).
" tmux comes first when both are set: an editor in tmux in Herdr talks to tmux (nesting is otherwise unsupported).

if exists('g:loaded_pane_navigate')
  finish
endif
let g:loaded_pane_navigate = 1

let s:direction = {'h': 'left', 'j': 'down', 'k': 'up', 'l': 'right'}

function! PaneNavigate(dir) abort
  let l:win = winnr()
  execute 'wincmd ' . a:dir
  if winnr() != l:win
    return
  endif
  if !empty($TMUX)
    call system('tmux select-pane -t ' . shellescape($TMUX_PANE) . ' -' . tr(a:dir, 'hjkl', 'LDUR'))
  elseif !empty($HERDR_PANE_ID)
    let l:nav = get(g:, 'pane_navigate_herdr', expand('~/.local/bin/herdr-navigate'))
    if executable(l:nav)
      call system(shellescape(l:nav) . ' ' . s:direction[a:dir] . ' --panes-only ' . shellescape($HERDR_PANE_ID))
    else
      call system('herdr pane focus --pane ' . shellescape($HERDR_PANE_ID) . ' --direction ' . s:direction[a:dir])
    endif
  endif
endfunction

" Ctrl+h/j/k/l in Normal mode (Insert mode keeps Ctrl+h as backspace and Ctrl+j/k for completion); Ctrl+Alt+arrows in
" Normal, Visual, Insert and Terminal mode, since tmux and Herdr send them to the editor whatever its mode.
function! PaneNavigateMap() abort
  for l:dir in ['h', 'j', 'k', 'l']
    execute 'nnoremap <silent> <C-' . l:dir . '> :<C-u>call PaneNavigate("' . l:dir . '")<CR>'
  endfor
  for [l:arrow, l:dir] in [['Left', 'h'], ['Down', 'j'], ['Up', 'k'], ['Right', 'l']]
    let l:call = 'call PaneNavigate("' . l:dir . '")<CR>'
    execute 'nnoremap <silent> <C-M-' . l:arrow . '> :<C-u>' . l:call
    execute 'xnoremap <silent> <C-M-' . l:arrow . '> :<C-u>' . l:call
    execute 'inoremap <silent> <C-M-' . l:arrow . '> <C-\><C-n>:' . l:call
    if exists(':tnoremap') == 2
      execute 'tnoremap <silent> <C-M-' . l:arrow . '> <C-\><C-n>:' . l:call
    endif
  endfor
endfunction

" Vim maps here (~/.vimrc has run already). Neovim and LunarVim call PaneNavigateMap() again after their own keymaps.
call PaneNavigateMap()
