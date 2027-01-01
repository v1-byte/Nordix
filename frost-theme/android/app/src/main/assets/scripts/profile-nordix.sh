# /etc/profile.d/nordix.sh - dibaca shell login. Ditulis ulang oleh aplikasi; ubah di ~/.profile.
case $- in
  *i*) ;;
  *) return 0 2>/dev/null ;;
esac

# Sesi pertama: siapkan paket. Bila gagal, dicoba lagi di sesi berikutnya.
if [ ! -f /etc/nordix-terminal-ready ] && [ -z "${NORDIX_SETUP_TRIED:-}" ]; then
  export NORDIX_SETUP_TRIED=1
  sh /usr/local/bin/nordix-setup
fi

# Pindah ke bash begitu tersedia dan benar-benar bisa jalan.
if [ -z "${BASH_VERSION:-}" ] && /bin/bash -c : >/dev/null 2>&1; then
  export SHELL=/bin/bash
  exec /bin/bash -l
fi

export EDITOR=nano
alias ll='ls -la'
alias la='ls -A'
if [ -n "${BASH_VERSION:-}" ]; then
  PS1='\[\e[1;31m\]\u@nordix\[\e[0m\]:\[\e[1;36m\]\w\[\e[0m\]\$ '
  [ -r /usr/share/bash-completion/bash_completion ] && . /usr/share/bash-completion/bash_completion
  HISTSIZE=5000
  shopt -s histappend checkwinsize
else
  PS1='root@nordix:\w# '
fi
