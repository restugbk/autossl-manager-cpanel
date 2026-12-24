#!/usr/bin/env bash
#
# ╔══════════════════════════════════════════════════════════╗
# ║                    AUTOSSL MANAGER                       ║
# ║            cPanel & WHM  •  Powered by RESTUGBK          ║
# ╚══════════════════════════════════════════════════════════╝
#
# Menu      sudo bash autossl-manager.sh
# Baca      sudo bash autossl-manager.sh --cek username
# Jalankan  sudo bash autossl-manager.sh --run username
# Semua domain dalam SATU akun  sudo bash autossl-manager.sh username
#
# https://github.com/restugbk/autossl-manager

# Setiap operasi mengembalikan status sendiri agar menu tetap hidup jika UAPI gagal.
set -uo pipefail
export PATH=/usr/local/cpanel/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
export LC_ALL=C
readonly CP=/usr/local/cpanel
readonly USERS=/var/cpanel/users
readonly STORE=/root/.autossl-manager
readonly VERSION=1.0.1

reset='' bold='' cyan='' blue='' green='' yellow='' red='' pink='' gray=''
if [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-} != dumb ]]; then
    reset=$'\e[0m'; bold=$'\e[1m'; cyan=$'\e[1;36m'; blue=$'\e[1;34m'
    green=$'\e[1;32m'; yellow=$'\e[1;33m'; red=$'\e[1;31m'
    pink=$'\e[1;35m'; gray=$'\e[90m'
fi

info() { printf '  %s›%s %s\n' "$cyan" "$reset" "$*"; }
ok()   { printf '  %s✓%s %s\n' "$green" "$reset" "$*"; }
warn() { printf '  %s!%s %s\n' "$yellow" "$reset" "$*" >&2; }
fail() { printf '  %s✗%s %s\n' "$red" "$reset" "$*" >&2; return 1; }
title(){ printf '\n  %s▌ %s%s\n' "$cyan" "$*" "$reset"; }
ask() {
    local reply
    read -r -p "  ${yellow}$1 [y/N] ${reset}" reply || return 1
    [[ $reply =~ ^([yY]|[yY][aA]|[yY][eE][sS])$ ]]
}

usage() {
    cat <<'HELP'
AutoSSL Manager · RESTUGBK
  bash autossl-manager.sh                   Buka menu interaktif
  bash autossl-manager.sh --cek [user]      Baca status tanpa perubahan
  bash autossl-manager.sh --run [user]      Jalankan dengan pengecualian saat ini
  bash autossl-manager.sh --aktif [user]    Sertakan semua domain dan jalankan
  bash autossl-manager.sh USERNAME          Sama dengan --aktif USERNAME
  bash autossl-manager.sh --help            Tampilkan bantuan
  bash autossl-manager.sh --version         Tampilkan versi

Mode --aktif dan USERNAME langsung memproses satu akun tanpa konfirmasi.
Gunakan --cek dulu jika ada domain yang sengaja dikecualikan.
HELP
}

requirements() {
    (( EUID == 0 )) || { fail 'Jalankan sebagai root dari WHM Terminal atau gunakan sudo bash.'; return 1; }
    [[ -x $CP/bin/uapi && -x $CP/bin/autossl_check && -d $USERS ]] ||
        { fail 'UAPI atau AutoSSL tidak ditemukan. Gunakan server cPanel & WHM.'; return 1; }
    command -v awk >/dev/null || { fail 'awk belum tersedia di server.'; return 1; }
    command -v jq >/dev/null || { fail 'Pasang jq melalui dnf install jq atau apt install jq.'; return 1; }
}

# Variabel account, primary, inventory, excluded, folder bersifat lokal di action().
# UAPI bisa mengembalikan exit code 0 walaupun result.status bernilai 0.
api() {
    "$CP/bin/uapi" --output=json --user="$account" "$@" |
        jq -cse '
            if length != 1 or (.[0].result | type) != "object" then
                error("Respons UAPI tidak valid")
            else .[0].result end
            | if (.status | tostring) == "1" then .
              else error((.errors // .messages // "UAPI gagal") | tojson) end'
}

# Hanya teruskan nama DNS satu per satu dari respons cPanel atau cadangan terverifikasi.
domain_array() {
    jq -ce '
        if type == "array" and all(.[];
            type == "string" and length > 0 and length <= 254 and
            test("^(\\*\\.)?[a-zA-Z0-9_-]+(\\.[a-zA-Z0-9_-]+)*\\z"))
        then map(ascii_downcase) | unique
        else error("Daftar domain tidak valid") end'
}

read_exclusions() {
    api SSL get_autossl_excluded_domains |
        jq -ce 'if (.data|type) == "array" then [.data[].excluded_domain]
                else error("Daftar pengecualian tidak terbaca") end' | domain_array
}

load_account() {
    local data
    [[ $account =~ ^[a-z0-9][a-z0-9_-]*$ && $account != root && $account != system ]] ||
        { fail 'Format username cPanel tidak valid.'; return 1; }
    [[ -f $USERS/$account && ! -L $USERS/$account ]] ||
        { fail "Akun cPanel $account tidak ditemukan."; return 1; }
    data=$(api DomainInfo list_domains) || { fail 'Tidak dapat membaca data akun.'; return 1; }
    primary=$(jq -er '.data.main_domain | select(type == "string" and length > 0) | ascii_downcase' <<< "$data") ||
        { fail 'Domain utama tidak terbaca. Periksa data akun di WHM.'; return 1; }
    inventory=$(jq -ce '.data | [.main_domain, .addon_domains[]?, .sub_domains[]?, .parked_domains[]?]' \
        <<< "$data" | domain_array) || return 1
    excluded=$(read_exclusions) || { fail 'Gagal membaca pengecualian.'; return 1; }
    folder="$STORE/$account"
    title "$account  ·  $primary"
}

# Hanya nama domain yang sudah divalidasi yang dicetak sebagai teks mentah.
print_domains() {
    if [[ $1 == '[]' ]]; then info 'Tidak ada.'; return 0; fi
    jq -r 'to_entries[] | "    [\(.key+1)]  \(.value)"' <<< "$1"
}

problems() {
    local data
    data=$(api SSL get_autossl_problems | jq -ce '.data | select(type=="array")') ||
        { fail 'Status masalah tidak terbaca. Cek WHM → Manage AutoSSL → Logs.'; return 1; }
    if [[ $data != '[]' ]]; then
        warn 'cPanel mencatat masalah AutoSSL. Periksa detail berikut.'
        jq . <<< "$data"
        return 2
    fi
    if [[ $excluded != '[]' ]]; then
        warn "$(jq 'length' <<< "$excluded") nama ada di daftar pengecualian. Cek menu 3 untuk rinciannya."
    fi
    info 'Daftar masalah UAPI kosong. Lihat status TLS tiap website di log dan uji HTTPS secara terpisah.'
}

show_status() {
    title 'Domain utama, addon, subdomain dan alias'
    print_domains "$inventory"
    title 'Pengecualian AutoSSL'
    print_domains "$excluded"
    title 'Masalah yang tercatat'
    problems
}

run_check() {
    local -a pipeline
    local api_rc=0
    info "Menjalankan AutoSSL untuk $account …"
    # Tetap tampilkan log langsung. Kode 42 menandai setidaknya satu situs
    # yang dilewati. Status awal Defective bisa pulih pada akhir proses.
    "$CP/bin/autossl_check" --user="$account" 2>&1 | awk '
        { print; fflush() }
        /COMPLETELY_EXCLUDED/ { skipped = 1 }
        END { if (skipped) exit 42 }'
    pipeline=("${PIPESTATUS[@]}")
    if (( pipeline[0] != 0 )); then
        fail 'AutoSSL gagal dijalankan. Periksa WHM → Manage AutoSSL → Logs.'
        return 1
    fi
    title 'Hasil pemeriksaan akun'
    case ${pipeline[1]} in
        42)
            warn 'COMPLETELY_EXCLUDED — AutoSSL melewati setidaknya satu website.'
            warn 'Untuk menyertakan semua nama, pilih menu 1. Untuk nama tertentu, pilih 4 lalu 2.'
            ;;
        0) ;;
        *) fail 'Gagal membaca log AutoSSL. Periksa WHM → Manage AutoSSL → Logs.'; return 1 ;;
    esac
    problems || api_rc=$?
    if (( api_rc != 0 )); then return "$api_rc"; fi
    if (( pipeline[1] == 42 )); then return 2; fi
    return 0
}

save_backup() (
    umask 077
    local stamp out
    [[ ! -L $STORE && ! -L $folder ]] || { fail 'Folder cadangan berupa symlink.'; return 1; }
    mkdir -p -m 700 -- "$folder" || return 1
    stamp=$(date -u +%Y%m%dT%H%M%SZ) || return 1
    out=$(mktemp "$folder/$stamp-XXXXXXXX.json") || return 1
    if ! jq -n --arg user "$account" --arg main "$primary" --arg utc "$stamp" \
        --argjson list "$excluded" \
        '{schema:1, user:$user, primary:$main, utc:$utc, excluded:$list}' > "$out"; then
        rm -f -- "$out"
        fail 'Gagal menulis cadangan. Tidak ada perubahan.'
        return 1
    fi
    ok "Cadangan tersimpan di $out"
)

# Periksa perubahan lain sebelum menulis dan verifikasi hasil langsung dari cPanel.
update_list() {
    local method=$1 selected=$2 expected=$3 before after csv
    local -a args=()
    if [[ $expected == "$excluded" ]]; then info 'Daftar sudah sesuai.'; return 0; fi
    csv=$(jq -er 'join(",")' <<< "$selected") || return 1
    if [[ -n $csv ]]; then
        args+=("domains=$csv")
    elif [[ $method != set_autossl_excluded_domains || $expected != '[]' ]]; then
        fail 'Tidak ada domain terpilih.'; return 1
    fi
    before=$(read_exclusions) || return 1
    [[ $before == "$excluded" ]] || { fail 'Daftar berubah di sesi lain. Cek ulang dulu.'; return 1; }
    save_backup || { fail 'Perubahan dibatalkan karena cadangan gagal.'; return 1; }
    api SSL "$method" "${args[@]}" >/dev/null ||
        { fail 'UAPI gagal memperbarui daftar. Periksa status akun.'; return 1; }
    after=$(read_exclusions) || { fail 'Perubahan belum bisa diverifikasi.'; return 1; }
    [[ $after == "$expected" ]] || { fail 'Daftar di server berbeda dari target. Periksa menu 3.'; return 1; }
    excluded=$after
    ok 'Perubahan daftar pengecualian sudah diverifikasi.'
}

# Pilihan bernomor mencegah nama dari akun lain ikut terkirim ke UAPI.
edit_domains() {
    local mode=$1 choices method picks selected expected
    if [[ $mode == include ]]; then
        choices=$excluded
        method=remove_autossl_excluded_domains
        title 'Sertakan domain pilihan ke AutoSSL'
    else
        choices=$(jq -c --argjson old "$excluded" '. - $old' <<< "$inventory") || return 1
        method=add_autossl_excluded_domains
        title 'Kecualikan domain pilihan dari AutoSSL'
        warn 'AutoSSL akan melewati nama yang dipilih pada pengecekan berikutnya.'
    fi
    if [[ $choices == '[]' ]]; then info 'Tidak ada domain yang bisa dipilih.'; return 0; fi
    print_domains "$choices"
    read -r -p '  Nomor domain (contoh 1,3 atau Enter untuk batal)  ' picks || return 1
    [[ -n $picks ]] || return 0
    selected=$(jq -ce --arg p "$picks" '
        . as $list | ($p | split(",") | map(gsub("^ +| +$";""))) as $ids
        | if ($ids | length)>0 and all($ids[];
            test("^[1-9][0-9]{0,6}\\z") and (tonumber <= ($list|length)))
          then [$ids[] | $list[tonumber-1]] | unique
          else error("Gunakan nomor yang tampil di daftar") end' <<< "$choices") || return 1
    if [[ $mode == include ]]; then
        expected=$(jq -c --argjson pick "$selected" '. - $pick' <<< "$excluded") || return 1
    else
        expected=$(jq -c --argjson pick "$selected" '. + $pick | unique' <<< "$excluded") || return 1
    fi
    info "Domain terpilih  $(jq -r 'join(", ")' <<< "$selected")"
    ask 'Terapkan perubahan?' || { info 'Dibatalkan.'; return 0; }
    update_list "$method" "$selected" "$expected" || return 1
    info 'Gunakan menu 2 untuk menjalankan AutoSSL sekarang.'
}

restore_backup() {
    local n i file target
    local -a files=()
    [[ ! -L $STORE && ! -L $folder ]] || { fail 'Folder cadangan tidak valid.'; return 1; }
    for file in "$folder"/*.json; do
        [[ -f $file && ! -L $file && -O $file ]] && files+=("$file")
    done
    if (( ${#files[@]} == 0 )); then info 'Akun ini belum punya cadangan.'; return 0; fi
    title 'Cadangan akun ini · waktu UTC, terbaru di atas'
    for ((i=${#files[@]}-1; i>=0; i--)); do
        printf '    [%d]  %s\n' "$((${#files[@]}-i))" "${files[i]##*/}"
    done
    read -r -p '  Nomor cadangan (Enter untuk batal)  ' n || return 1
    [[ -n $n ]] || return 0
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && (( n <= ${#files[@]} )) ||
        { fail 'Nomor cadangan tidak valid.'; return 1; }
    file=${files[${#files[@]}-n]}
    target=$(jq -ces --arg u "$account" --arg p "$primary" '
        if length == 1 and .[0].schema == 1 and .[0].user == $u and .[0].primary == $p
        then .[0].excluded else error("Cadangan tidak cocok dengan akun ini") end' \
        "$file" | domain_array) || { fail 'Cadangan tidak bisa dipakai.'; return 1; }
    title 'Pengecualian saat ini'
    print_domains "$excluded"
    title 'Pengecualian setelah pemulihan'
    print_domains "$target"
    warn 'Pemulihan mengganti seluruh daftar pengecualian akun ini. Sertifikat terpasang tidak diubah.'
    ask 'Pulihkan daftar di atas?' || { info 'Dibatalkan.'; return 0; }
    # UAPI set_autossl_excluded_domains tanpa parameter mengosongkan daftar.
    update_list set_autossl_excluded_domains "$target" "$target"
}

action() {
    local op=$1 account=${2:-} source_mode=${3:-menu}
    local primary inventory folder excluded
    if [[ $op == active && $source_mode == cli ]]; then
        warn 'Mode cepat menyertakan kembali semua domain akun ini tanpa konfirmasi tambahan.'
    fi
    if [[ -z $account ]]; then
        read -r -p '  Username cPanel  ' account || return 1
    fi
    load_account || return 1
    case "$op" in
        active)
            if [[ $excluded != '[]' ]]; then
                title 'Semua nama berikut akan disertakan lagi'
                print_domains "$excluded"
                if [[ $source_mode == menu ]]; then
                    ask "Sertakan semuanya dan jalankan AutoSSL untuk $account?" ||
                        { info 'Dibatalkan.'; return 0; }
                fi
                update_list remove_autossl_excluded_domains "$excluded" '[]' || return 1
            else
                info 'Semua nama sudah masuk cakupan pemeriksaan.'
            fi
            run_check ;;
        run)     run_check ;;
        status)  show_status ;;
        include) edit_domains include ;;
        exclude) edit_domains exclude ;;
        backup)  save_backup ;;
        restore) restore_backup ;;
        *) fail 'Aksi tidak dikenal.' ;;
    esac
}

header() {
    local v='?' os='Linux'
    if [[ -r $CP/version ]]; then IFS= read -r v < "$CP/version" || :; fi
    if [[ -r /etc/os-release ]]; then
        os=$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | tr -d '"')
    fi
    if [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; then printf '\033[2J\033[H'; fi
    if [[ ${COLUMNS:-80} =~ ^[1-9][0-9]{0,5}$ ]] && (( ${COLUMNS:-80} >= 62 )); then
        printf '%s\n' "$cyan" \
            '    █████╗ ██╗   ██╗████████╗ ██████╗ ███████╗███████╗██╗     ' \
            '   ██╔══██╗██║   ██║╚══██╔══╝██╔═══██╗██╔════╝██╔════╝██║     ' \
            "   ${blue}███████║██║   ██║   ██║   ██║   ██║███████╗███████╗██║     " \
            '   ██╔══██║██║   ██║   ██║   ██║   ██║╚════██║╚════██║██║     ' \
            '   ██║  ██║╚██████╔╝   ██║   ╚██████╔╝███████║███████║███████╗' \
            "   ╚═╝  ╚═╝ ╚═════╝    ╚═╝    ╚═════╝ ╚══════╝╚══════╝╚══════╝${reset}"
    fi
    printf '   %sAUTOSSL MANAGER v%s%s   %sPOWERED BY RESTUGBK%s\n' "$pink" "$VERSION" "$reset" "$yellow" "$reset"
    printf '   %shttps://github.com/restugbk/autossl-manager%s\n' "$gray" "$reset"
    printf '   %s%s%s  ·  cPanel & WHM %s\n' "$bold" "$os" "$reset" "$v"
}

menu() {
    local choice
    while :; do
        header
        printf '\n   %s── AUTOSSL ─────────────────────────────────────%s\n' "$cyan" "$reset"
        printf '   %s[1]%s  Sertakan semua domain + jalankan AutoSSL\n' "$green" "$reset"
        printf '   %s[2]%s  Jalankan AutoSSL dengan pengecualian saat ini\n' "$green" "$reset"
        printf '   %s[3]%s  Cek domain, pengecualian dan masalah\n' "$green" "$reset"
        printf '   %s── DOMAIN ──────────────────────────────────────%s\n' "$cyan" "$reset"
        printf '   %s[4]%s  Sertakan domain pilihan\n' "$cyan" "$reset"
        printf '   %s[5]%s  Kecualikan domain pilihan\n' "$yellow" "$reset"
        printf '   %s── CADANGAN ────────────────────────────────────%s\n' "$cyan" "$reset"
        printf '   %s[6]%s  Simpan daftar pengecualian\n' "$pink" "$reset"
        printf '   %s[7]%s  Pulihkan daftar pengecualian\n' "$pink" "$reset"
        printf '   %s[0]%s  Keluar\n\n' "$yellow" "$reset"
        read -r -p "  ${cyan}Pilih menu [0-7]  ${reset}" choice || return 0
        case "$choice" in
            1) action active ;;
            2) action run ;;
            3) action status ;;
            4) action include ;;
            5) action exclude ;;
            6) action backup ;;
            7) action restore ;;
            0) ok 'Sampai jumpa, bro!'; return 0 ;;
            *) warn 'Pilih angka 0 sampai 7.' ;;
        esac
        printf '\n'
        read -r -p '  Tekan Enter untuk kembali ke menu … ' _ || return 0
    done
}

main() {
    local op
    case "${1:-}" in
        -h|--help) usage; return 0 ;;
        -V|--version) printf 'AutoSSL Manager %s\n' "$VERSION"; return 0 ;;
        --cek) op=status; shift ;;
        --run) op=run; shift ;;
        --aktif) op=active; shift ;;
        -*) usage >&2; return 1 ;;
        '') (( $# == 0 )) || { fail 'Username kosong.'; return 1; }; op=menu ;;
        *) op=active ;;
    esac
    (( $# <= 1 )) || { usage >&2; return 1; }
    requirements || return 1
    if [[ $op == menu ]]; then menu; else action "$op" "${1:-}" cli; fi
}

main "$@"
