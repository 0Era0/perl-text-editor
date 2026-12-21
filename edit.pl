#!/usr/bin/perl
use strict;
use warnings;
use utf8;
use Encode qw(decode encode FB_DEFAULT);
use Text::CharWidth qw(mbwidth);
use Time::HiRes qw(time);
use File::Basename qw(basename dirname);
use File::Path qw(make_path);
use File::Spec;
use Cwd ();
use POSIX ();
use Unicode::Normalize qw(NFD);
use Digest::SHA qw(sha256_hex);
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);
use Curses;

# ======================================================================
# MOTOR DE RESALTADO DE SINTAXIS (modular)
#
#   Syn::Theme   Temas: clase de token -> color/atributos (sin Curses).
#   Syn::Lexer   Analisis lexico por lineas (estados, parejas de delimitadores).
#   Syn::Lang    Registro de lenguajes, perfiles y deteccion por nombre/extension.
#   Syn::Doc     Cache incremental por documento (solo se recalcula lo cambiado).
#   Syn::Render  Dibujo con Curses y volcado ANSI (--highlight).
#   Syn          Fachada: opciones, parejas, auto-cierre, contexto.
#
# El motor no conoce el editor: recibe lineas de texto y devuelve "tramos"
# (clase, longitud). El editor solo pide los tramos de las lineas visibles.
# Para anadir un lenguaje basta con un perfil nuevo (ver Syn::Lang::register
# y el directorio syntax_dir de la configuracion).
# ======================================================================

# ----------------------------------------------------------------------
# Syn::Theme: de clase de token a estilo. Nada de Curses aqui.
#   Especificacion de un estilo:  "FG256/FG16 on BG256/BG16 bold dim ul italic rev"
#   FG256 se usa con 256 colores; FG16 con 16 u 8 colores. Cada color es un
#   numero 0-255 o un nombre (black red green yellow blue magenta cyan white,
#   gray y las variantes brillantes bred bgreen ... bwhite). Si falta FG16 se
#   calcula el color ANSI mas cercano, de modo que el tema respeta la paleta
#   de la terminal cuando solo hay 8 o 16 colores.
# ----------------------------------------------------------------------
{
package Syn::Theme;

my @ANSI16 = ([0,0,0],[205,0,0],[0,205,0],[205,205,0],[0,0,238],[205,0,205],[0,205,205],[229,229,229],
              [127,127,127],[255,0,0],[0,255,0],[255,255,0],[92,92,255],[255,0,255],[0,255,255],[255,255,255]);
my %NAME = (black => 0, red => 1, green => 2, yellow => 3, blue => 4, magenta => 5, cyan => 6, white => 7,
            gray => 8, grey => 8, bblack => 8, bred => 9, bgreen => 10, byellow => 11, bblue => 12,
            bmagenta => 13, bcyan => 14, bwhite => 15, default => -1, none => -1);

our $name  = 'default';
our $depth = 16;                # 256 | 16 | 8 | 0 (sin color)
our %user;                      # clase => especificacion puesta por el usuario
my  %cache;
my  %xcache;                    # estilos para exportar (RGB)

# Clases sin entrada propia heredan de otra.
my %FALLBACK = (todo => 'comment', escape => 'string', unterminated => 'error', bracket_error => 'error',
                funcdef => 'function', string_delim => 'string', regex => 'string', heredoc => 'string',
                link => 'url', quote => 'comment', code => 'string', tag => 'keyword', attribute => 'type');

my @BD = ('220/11', '171/13', '45/14', '114/10', '75/12', '209/9');            # por profundidad
my @BP = ('220/11', '215/3', '209/9', '223/11', '216/3', '210/9');             # parentesis
my @BS = ('45/14', '39/12', '81/6', '75/4', '117/14', '111/12');               # corchetes
my @BC = ('171/13', '135/5', '177/13', '141/5', '183/13', '147/5');            # llaves
my @BD_LIGHT = ('130/3', '90/5', '30/6', '28/2', '25/4', '160/1');
my @BP_LIGHT = ('130/3', '166/1', '94/3', '172/3', '130/3', '166/1');
my @BS_LIGHT = ('30/6', '25/4', '31/6', '24/4', '30/6', '25/4');
my @BC_LIGHT = ('90/5', '54/5', '126/5', '91/5', '90/5', '54/5');

sub _brackets { my ($d, $p, $s, $c) = @_; my %h;
    for my $i (0 .. 5) { $h{"bd$i"} = $d->[$i]; $h{"bp$i"} = $p->[$i]; $h{"bs$i"} = $s->[$i]; $h{"bc$i"} = $c->[$i]; }
    return %h; }

our %THEMES = (
    default => { _brackets(\@BD, \@BP, \@BS, \@BC),
        comment => '71/green',       todo => '220/11 bold',     string => '221/yellow',
        escape => '215/9',           number => '208/magenta',   boolean => '208/13 bold',
        constant => '141/13',        keyword => '170/magenta bold', builtin => '81/6',
        type => '114/10',            function => '111/12',      funcdef => '117/12 bold',
        variable => '255/15',        key => '116/cyan',         operator => '45/14',
        separator => '250/7',        regex => '209/9',          url => '39/12 ul',
        path => '79/6',              section => '51/14 bold',   meta => '141/13',
        attribute => '150/2',        tag => '75/12',            heading => '220/yellow bold',
        bold => 'bold',              italic => 'italic',        code => '186/yellow',
        link => '75/12 ul',          quote => '108/green',      error => '231/15 on 160/1',
        unterminated => '203/9 ul',  bracket_error => '231/15 on 160/1', match => '231/15 on 25/4 bold',
        cursorline => 'on 236/0',    linenr_cur => 'bold',
        diff_add => '114/10',        diff_del => '203/9',       trailing => 'on 88/1',
        wordmatch => 'ul',
    },
    light => { _brackets(\@BD_LIGHT, \@BP_LIGHT, \@BS_LIGHT, \@BC_LIGHT),
        comment => '28/green',       todo => '166/1 bold',      string => '130/yellow',
        escape => '166/1',           number => '166/magenta',   boolean => '166/5 bold',
        constant => '91/5',          keyword => '90/magenta bold', builtin => '30/6',
        type => '22/2',              function => '25/4',        funcdef => '24/4 bold',
        variable => '0/0',           key => '30/cyan',          operator => '30/6',
        separator => '240/8',        regex => '124/1',          url => '27/4 ul',
        path => '29/6',              section => '25/4 bold',    meta => '91/5',
        attribute => '28/2',         tag => '25/4',             heading => '130/3 bold',
        bold => 'bold',              italic => 'italic',        code => '94/3',
        link => '27/4 ul',           quote => '28/green',       error => '231/15 on 160/1',
        unterminated => '160/1 ul',  bracket_error => '231/15 on 160/1', match => '231/15 on 25/4 bold',
        cursorline => 'on 254/7',    linenr_cur => 'bold',
        diff_add => '28/2',          diff_del => '160/1',       trailing => 'on 217/9',
        wordmatch => 'ul',
    },
    # Sin colores: solo negrita, tenue y subrayado (terminales monocromas o gusto personal).
    mono => {
        comment => 'dim', todo => 'bold', string => '', escape => 'bold', number => '', boolean => 'bold',
        constant => 'bold', keyword => 'bold', builtin => 'bold', type => 'bold', function => '', funcdef => 'bold',
        variable => '', key => 'bold', operator => '', separator => '', regex => 'ul', url => 'ul', path => 'ul',
        section => 'bold ul', meta => 'dim', attribute => '', tag => 'bold', heading => 'bold ul', bold => 'bold',
        italic => 'italic', code => 'dim', link => 'ul', quote => 'dim', error => 'rev', unterminated => 'ul',
        bracket_error => 'rev', match => 'rev bold', cursorline => '', linenr_cur => 'bold',
        diff_add => 'bold', diff_del => 'dim', trailing => 'rev', wordmatch => 'ul',
        (map { ("bd$_" => ($_ % 2 ? 'bold' : ''), "bp$_" => '', "bs$_" => 'bold', "bc$_" => 'dim') } 0 .. 5),
    },
);

sub theme_names { return sort keys %THEMES }

sub set_theme {
    my ($n) = @_;
    return 0 unless defined $n && $THEMES{ lc $n };
    $name = lc $n; %cache = (); %xcache = (); return 1;
}
sub set_depth { my ($d) = @_; $depth = $d; %cache = (); }
sub override  { my ($class, $spec) = @_; $user{$class} = $spec; %cache = (); %xcache = (); }

sub _tok2n {
    my ($t) = @_;
    return -1 unless defined $t && length $t;
    $t = lc $t; $t =~ s/^bright[-_]?/b/;
    return $t + 0 if $t =~ /^\d+$/;
    return exists $NAME{$t} ? $NAME{$t} : -1;
}

sub xterm_rgb {
    my ($n) = @_;
    return @{ $ANSI16[$n] } if $n < 16;
    if ($n >= 232) { my $v = 8 + 10 * ($n - 232); return ($v, $v, $v); }
    $n -= 16; my @lv = (0, 95, 135, 175, 215, 255);
    return ($lv[int($n / 36)], $lv[int($n / 6) % 6], $lv[$n % 6]);
}

sub nearest16 {
    my ($n) = @_;
    return $n if $n < 16;
    my @c = xterm_rgb($n); my ($best, $bd) = (0, 1e9);
    for my $i (0 .. 15) {
        my $d = 0; $d += ($c[$_] - $ANSI16[$i][$_]) ** 2 for 0 .. 2;
        ($best, $bd) = ($i, $d) if $d < $bd;
    }
    return $best;
}

sub _parse {
    my ($spec) = @_;
    my %s = (fg => [undef, undef], bg => [undef, undef]);
    my $mode = 'fg';
    for my $t (split ' ', $spec // '') {
        if ($t eq 'on') { $mode = 'bg'; next }
        if ($t =~ /^(?:bold|dim|underline|ul|italic|rev|reverse)$/) {
            my $k = $t; $k = 'ul' if $k eq 'underline'; $k = 'rev' if $k eq 'reverse';
            $s{$k} = 1; next;
        }
        my ($a, $b) = split m{/}, $t, 2;
        $s{$mode} = [$a, $b];
    }
    return \%s;
}

# Elige el numero de color segun la profundidad disponible.
sub _resolve {
    my ($pair, $bold_ref) = @_;
    my ($a, $b) = @$pair;
    return -1 unless defined $a;
    my $n256 = _tok2n($a);
    return -1 if $n256 < 0 || $depth <= 0;
    return $n256 if $depth >= 256;
    my $n16 = defined $b ? _tok2n($b) : nearest16($n256);
    $n16 = nearest16($n256) if $n16 < 0;
    return $n16 if $depth >= 16;
    if ($n16 >= 8) { $$bold_ref = 1 if $bold_ref; return $n16 - 8; }
    return $n16;
}

# Estilo resuelto de una clase: { fg bg bold dim ul italic rev } (fg/bg -1 = por defecto).
sub style {
    my ($class) = @_;
    $class = '' unless defined $class;
    return $cache{$class} if exists $cache{$class};
    my $spec;
    my $c = $class;
    for (1 .. 4) {
        last unless length $c;
        if (exists $user{$c})             { $spec = $user{$c}; last }
        if (exists $THEMES{$name}{$c})    { $spec = $THEMES{$name}{$c}; last }
        $c = $FALLBACK{$c} // '';
    }
    my $p = _parse($spec // '');
    my $bold = $p->{bold} ? 1 : 0;
    my %st = (fg => _resolve($p->{fg}, \$bold), bg => _resolve($p->{bg}), bold => $bold,
              dim => $p->{dim} ? 1 : 0, ul => $p->{ul} ? 1 : 0, italic => $p->{italic} ? 1 : 0, rev => $p->{rev} ? 1 : 0);
    return $cache{$class} = \%st;
}

# Estilo en RGB para exportar (HTML, RTF, PDF), independiente de la terminal.
sub export_style {
    my ($class, $theme) = @_;
    $class = '' unless defined $class;
    $theme = 'light' unless $THEMES{$theme // ''};
    my $k = "$theme\0$class";
    return $xcache{$k} if $xcache{$k};
    my ($spec, $c) = (undef, $class);
    for (1 .. 4) {
        last unless length $c;
        if ($theme eq $name && exists $user{$c}) { $spec = $user{$c}; last }
        if (exists $THEMES{$theme}{$c})          { $spec = $THEMES{$theme}{$c}; last }
        $c = $FALLBACK{$c} // '';
    }
    my $p = _parse($spec // '');
    my %st = (bold => $p->{bold} ? 1 : 0, italic => $p->{italic} ? 1 : 0, ul => $p->{ul} ? 1 : 0);
    for my $w (qw(fg bg)) { my $n = _tok2n($p->{$w}[0]); $st{$w} = $n >= 0 ? [xterm_rgb($n)] : undef }
    $st{fg} = [128, 128, 128] if !$st{fg} && $p->{dim};
    return $xcache{$k} = \%st;
}

sub export_page {
    my ($theme) = @_;
    return $theme eq 'default' ? { bg => [30, 30, 30],    fg => [212, 212, 212], gutter => [120, 120, 120] }
                               : { bg => [255, 255, 255], fg => [0, 0, 0],       gutter => [130, 130, 130] };
}

}  # Syn::Theme

# ----------------------------------------------------------------------
# Syn::Lexer: analisis lexico de UNA linea a partir del estado en que
# termino la anterior. Devuelve ($tramos, $estado_final).
#
#   $tramos  lista plana (clase, longitud, clase, longitud, ...)
#   $estado  texto: pila de estados lexicos + pila de delimitadores abiertos
#
# Un perfil tiene "states". Cada estado es de uno de tres tipos:
#   reglas   lista de [ regex, clase, accion, guarda ] (se prueban en orden)
#   string   texto delimitado (cadenas, comentarios de bloque), puede seguir
#            en la linea siguiente o terminar con error si es de una linea
#   lines    lineas completas (POD, heredoc, bloques de codigo, YAML |)
# Acciones: #push:NOMBRE  #pop  #set:NOMBRE  #pushnext:NOMBRE[=ARGS]
# (pushnext entra en el estado al terminar la linea; ARGS: numeros de grupo
# separados por coma o @indent).  Clase '#bracket' = delimitador con color de nivel.
# Clase con codigo (scanner): sub { ($ctx, $pos, @grupos) } -> [clase,long,...] o undef.
# ----------------------------------------------------------------------
{
package Syn::Lexer;

our $BR_MODE   = 'depth';       # depth: color por nivel | type: paleta propia por tipo
our $BR_LEVELS = 6;
our $MAX_BR    = 400;
our $INIT      = "\x1e";        # estado inicial: pilas vacias

my %CLOSE_OF = (')' => '(', ']' => '[', '}' => '{');
my %IS_OPEN  = ('(' => 1, '[' => 1, '{' => 1);
my %TYPE_LET = ('(' => 'p', '[' => 's', '{' => 'c');
my %CLOSER   = ('(' => ')', '[' => ']', '{' => '}', '<' => '>');

our $URL  = qr{\b(?:https?|ftps?|sftp|ssh|git|file|wss?)://[^\s"'<>`)\]\\]+(?<![.,;:!?'])};
our $PATH = qr{(?<![\w./~:%\$\@-])(?:~[\w-]*|\.{1,2})?/(?:[\w.@+%~=,-]+/?)+(?<![.,;:])};
our $TODO = qr/\b(?:TODO|FIXME|XXX|HACK|BUG|NOTE|OJO|NOTA)\b:?/;
our $NUM  = qr/(?<![\w.\$\@%])(?:0[xX][\da-fA-F_]+|0[bB][01_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?)(?![\w])/;

my $ESC = qr/\\(?:x\{[0-9a-fA-F]+\}|x[0-9a-fA-F]{1,2}|u\{[0-9a-fA-F]{1,6}\}|u[0-9a-fA-F]{4}|[0-7]{1,3}|.)/s;

# Como partir el cuerpo de una cadena o comentario en subtokens.
my %SPLIT_DEF = (
    plain   => [],
    esc     => [[$ESC, 'escape']],
    str     => [[$ESC, 'escape'], [$URL, 'url'], [$PATH, 'path']],
    sq      => [[qr/\\[\\']/, 'escape'], [$URL, 'url'], [$PATH, 'path']],
    dq      => [[$ESC, 'escape'], [qr/[\$\@](?:\{\w+\}|[A-Za-z_]\w*(?:::\w+)*|\d+)/, 'variable'], [$URL, 'url'], [$PATH, 'path']],
    sh      => [[qr/\\./s, 'escape'], [qr/\$(?:\{[^}\n]*\}|[A-Za-z_]\w*|[0-9\@*#?\$!-])/, 'variable'], [$URL, 'url'], [$PATH, 'path']],
    tpl     => [[$ESC, 'escape'], [qr/\$\{[^}\n]*\}/, 'variable'], [$URL, 'url'], [$PATH, 'path']],
    pyf     => [[$ESC, 'escape'], [qr/\{\{|\}\}/, 'string'], [qr/\{[^{}\n]*\}/, 'variable'], [$URL, 'url'], [$PATH, 'path']],
    comment => [[$URL, 'url'], [$TODO, 'todo']],
    ymlq    => [[qr/\\./s, 'escape'], [$URL, 'url']],
);
my %SPLIT;
for my $k (keys %SPLIT_DEF) {
    my $defs = $SPLIT_DEF{$k};
    if (!@$defs) { $SPLIT{$k} = { re => undef, cls => [] }; next; }
    my $src = join '|', map { "(?<s$_>$defs->[$_][0])" } 0 .. $#$defs;
    $SPLIT{$k} = { re => qr/$src/, cls => [ map { $_->[1] } @$defs ] };
}

sub push_run {
    my ($o, $c, $n) = @_;
    return unless $n > 0;
    if (@$o && $o->[-2] eq $c) { $o->[-1] += $n } else { push @$o, $c, $n }
}

sub split_runs {
    my ($text, $base, $name, $out) = @_;
    my $n = length $text;
    return if $n == 0;
    my $sp = $SPLIT{ $name // 'plain' } || $SPLIT{plain};
    if (!$sp->{re}) { push_run($out, $base, $n); return; }
    my $re = $sp->{re}; my $cls = $sp->{cls};
    my $pos = 0;
    while ($text =~ /$re/g) {
        my ($s, $e) = ($-[0], $+[0]);
        next if $e == $s;
        my $c;
        for my $k (0 .. $#$cls) { if (defined $+{"s$k"}) { $c = $cls->[$k]; last } }
        push_run($out, $base, $s - $pos) if $s > $pos;
        push_run($out, $c, $e - $s);
        $pos = $e;
    }
    push_run($out, $base, $n - $pos) if $pos < $n;
}

# Busca el cierre de un delimitador (con escapes y anidamiento de pares). Devuelve el
# indice siguiente al cierre, o undef si no cierra en la linea.
sub scan_delim {
    my ($s, $i, $open) = @_;
    my $close = $CLOSER{$open} // $open;
    my $depth = 1; my $n = length $s;
    while ($i < $n) {
        my $c = substr($s, $i, 1);
        if ($c eq '\\') { $i += 2; next }
        if ($open ne $close) {
            if    ($c eq $open)  { $depth++ }
            elsif ($c eq $close) { return $i + 1 unless --$depth }
        } elsif ($c eq $close) { return $i + 1 }
        $i++;
    }
    return undef;
}

# Como scan_delim, pero reanudable: devuelve el indice tras el cierre, o (undef, nivel_pendiente)
# si la linea termina antes (citas de varias lineas: qw( ... ) abierto).
sub scan_delim_ex {
    my ($s, $i, $open, $depth) = @_;
    my $close = $CLOSER{$open} // $open;
    my $n = length $s;
    while ($i < $n) {
        my $c = substr($s, $i, 1);
        if ($c eq '\\') { $i += 2; next }
        if ($open ne $close) {
            if    ($c eq $open)  { $depth++ }
            elsif ($c eq $close) { return ($i + 1) unless --$depth }
        } elsif ($c eq $close) { return ($i + 1) }
        $i++;
    }
    return (undef, $depth);
}

# Resto de la linea como comentario (con URLs y marcas TODO resaltadas).
sub rest_comment {
    my ($class) = @_;
    $class //= 'comment';
    return sub {
        my ($ctx, $pos) = @_;
        my @o; split_runs(substr($ctx->{line}, $pos), $class, 'comment', \@o);
        return \@o;
    };
}

# Cadena de una sola linea delimitada por $q (comillas balanceadas en la linea).
# Si no cierra, la comilla se deja como texto normal (ideal para archivos de configuracion).
sub quoted_scanner {
    my ($class, $split) = @_;
    return sub {
        my ($ctx, $pos) = @_;
        my $s = $ctx->{line}; my $q = substr($s, $pos, 1);
        my $e = scan_delim($s, $pos + 1, $q);
        return undef unless defined $e;
        my @o; push_run(\@o, $class, 1);
        split_runs(substr($s, $pos + 1, $e - $pos - 2), $class, $split // 'str', \@o);
        push_run(\@o, $class, 1);
        return \@o;
    };
}

# Palabras clave como expresion regular: \b(?:a|b|c)\b, las mas largas primero.
sub kw {
    my @w = sort { length($b) <=> length($a) || $a cmp $b } @_;
    my $alt = join '|', map { quotemeta } @w;
    return qr/\b(?:$alt)\b/;
}

# ?Hay un valor justo antes? (para distinguir division de expresion regular).
sub value_before {
    my ($ctx, $pre) = @_;
    my ($c, $t) = ($ctx->{prev_cls}, $ctx->{prev_txt});
    return 0 if $t eq '';
    return 1 if $c =~ /^(?:variable|number|string|boolean|constant|regex|escape|key|type)$/;
    return 1 if $t =~ /^[)\]}]$/;
    return 0 if $c =~ /^(?:operator|separator|keyword)$/;
    return 0 if $t =~ /^[(\[{]$/;
    if ($t =~ /^[A-Za-z_\$][\w\$]*$/) { return ($pre && $pre->{$t}) ? 0 : 1 }
    return 0;
}

sub at_line_start { my ($ctx) = @_; return substr($ctx->{line}, 0, $ctx->{pos}) !~ /\S/ ? 1 : 0 }

# ---- compilacion de perfiles ----------------------------------------
sub _act {
    my ($a) = @_;
    return undef unless defined $a && length $a;
    return ['pop'] if $a eq '#pop';
    return ['popreset'] if $a eq '#popreset';          # sale del estado y reinicia la pila de delimitadores
    if ($a =~ /^#(push|set|pushnext):([\w]+)(?:=(.+))?$/) { return [$1, $2, $3] }
    die "Accion de resaltado desconocida: $a\n";
}

sub compile {
    my ($p) = @_;
    return $p->{cstates} if $p->{cstates};
    my %c;
    for my $n (keys %{ $p->{states} }) {
        my $s = $p->{states}{$n};
        $s = { kind => 'rules', rules => $s } if ref $s eq 'ARRAY';
        my %o = %$s;
        $o{kind} //= 'rules';
        if ($o{kind} eq 'delim') { $o{class} //= 'string' }
        elsif ($o{kind} eq 'rules') {
            my @r;
            for my $r (@{ $o{rules} }) {
                my ($re, $cls, $act, $guard) = @$r;
                push @r, [qr/\G(?:$re)/, $cls, _act($act), $guard];
            }
            $o{rules} = \@r;
        } elsif ($o{kind} eq 'string') {
            my $t = $o{term};
            my $esc = $o{escape} // 0;
            if ($esc eq 'double') {                 # '' dentro de la cadena (YAML, SQL)
                $o{re} = qr/\G(?<body>(?:$t$t|(?!$t).)*)(?<term>$t)?/s;
            } elsif ($esc) {
                $o{re} = qr/\G(?<body>(?:\\.|(?!$t)[^\\])*)(?<cont>\\\z)?(?<term>$t)?/s;
            } else {
                $o{re} = qr/\G(?<body>(?:(?!$t).)*)(?<term>$t)?/s;
            }
            $o{class} //= 'string';
        } else {
            $o{class} //= 'string';
        }
        $c{$n} = \%o;
    }
    return $p->{cstates} = \%c;
}

# ---- el analizador ----------------------------------------------------
sub _bracket_class {
    my ($c, $br) = @_;           # $br: pila (ya con el delimitador de este nivel como ultimo si es apertura)
    if ($IS_OPEN{$c}) {
        my $lvl = $#$br;         # nivel de esta apertura (0 = exterior)
        if ($BR_MODE eq 'type') { my $n = grep { $_ eq $c } @$br; $lvl = $n - 1; return $TYPE_LET{$c} . ($lvl % $BR_LEVELS) }
        return 'bd' . ($lvl % $BR_LEVELS);
    }
    return undef;
}

sub lex_line {
    my ($prof, $line, $state) = @_;
    my $len = length $line;
    $state = $INIT unless defined $state && length $state;
    my ($lexs, $brs) = split /\x1e/, $state, 2;
    $lexs //= ''; $brs //= '';
    my @stk  = length $lexs ? split(/\x1f/, $lexs) : ();
    my @br   = length $brs  ? split(//, $brs) : ();
    my @mark = (0) x @stk;
    my @out; my @pend;
    my $cs = $prof->{cstates} || compile($prof);
    my $track = $prof->{track};
    my $ctx = { line => $line, pos => 0, prev_cls => '', prev_txt => '', br => \@br, prof => $prof };
    my $pos = 0; my $guard = 0;

    while ($pos < $len) {
        last if ++$guard > 6 * $len + 64;          # seguridad ante bucles
        my $top = @stk ? $stk[-1] : 'root';
        my ($sname, $arg) = split /:/, $top, 2;
        my $st = $cs->{$sname};
        unless ($st) { if (@stk) { pop @stk; pop @mark; next } else { last } }
        my $kind = $st->{kind};

        if ($kind eq 'rules') {
            my $hit = 0;
            $ctx->{pos} = $pos;
            for my $r (@{ $st->{rules} }) {
                my ($re, $cls, $act, $gd) = @$r;
                pos($line) = $pos;
                next unless $line =~ $re;
                my $mend = $+[0];
                next if $mend == $pos && !ref $cls;
                if ($gd) { next unless $gd->($ctx) }
                my $run0 = scalar @out;
                my @caps; my @gs; my @ge;
                if (@- > 1) { for my $g (1 .. $#-) { push @gs, $-[$g]; push @ge, $+[$g]; push @caps, defined $-[$g] ? substr($line, $-[$g], $+[$g] - $-[$g]) : undef } }
                my $last_cls = '';
                if (ref $cls eq 'CODE') {
                    my $pairs = $cls->($ctx, $pos, @caps);
                    next unless $pairs;
                    my $tot = 0;
                    for (my $i = 0; $i < @$pairs; $i += 2) { push_run(\@out, $pairs->[$i], $pairs->[$i + 1]); $tot += $pairs->[$i + 1]; $last_cls = $pairs->[$i] if length $pairs->[$i] }
                    $mend = $pos + $tot;
                    if (defined $ctx->{push}) { push @stk, delete $ctx->{push}; push @mark, $run0 }
                } elsif (ref $cls eq 'ARRAY') {
                    my $cur = $pos;
                    for my $g (0 .. $#$cls) {
                        next unless defined $gs[$g];
                        push_run(\@out, '', $gs[$g] - $cur) if $gs[$g] > $cur;
                        push_run(\@out, $cls->[$g], $ge[$g] - $gs[$g]);
                        $last_cls = $cls->[$g] if length $cls->[$g];
                        $cur = $ge[$g];
                    }
                    push_run(\@out, '', $mend - $cur) if $mend > $cur;
                } elsif ($cls eq '#bracket') {
                    my $c = substr($line, $pos, 1); my $bc;
                    if ($IS_OPEN{$c}) { push @br, $c if @br < $MAX_BR; $bc = _bracket_class($c, \@br) // 'bracket_error'; }
                    elsif (@br && $br[-1] eq ($CLOSE_OF{$c} // '')) {
                        if ($BR_MODE eq 'type') { my $o = pop @br; my $n = grep { $_ eq $o } @br; $bc = $TYPE_LET{$o} . ($n % $BR_LEVELS) }
                        else { pop @br; $bc = 'bd' . (scalar(@br) % $BR_LEVELS) }
                    } else { $bc = 'bracket_error' }
                    push_run(\@out, $bc, 1); $last_cls = $bc;
                } else {
                    push_run(\@out, $cls, $mend - $pos); $last_cls = $cls;
                }
                if ($track) {
                    my $t = substr($line, $pos, $mend - $pos);
                    if ($t =~ /\S/) { $t =~ s/^\s+//; $t =~ s/\s+$//; $ctx->{prev_txt} = $t; $ctx->{prev_cls} = $last_cls; }
                }
                if ($act) {
                    my ($op, $nm, $as) = @$act;
                    my $entry;
                    if (defined $nm) {
                        $entry = $nm;
                        if (defined $as) {
                            my $v = '';
                            if ($as eq '@indent') { ($v) = $line =~ /^(\s*)/; $v = length $v }
                            else { $v = join '', map { $caps[$_ - 1] // '' } split /,/, $as }
                            $entry .= ":$v";
                        }
                    }
                    if    ($op eq 'push')     { push @stk, $entry; push @mark, $run0 }
                    elsif ($op eq 'pop')      { if (@stk) { pop @stk; pop @mark } }
                    elsif ($op eq 'popreset') { if (@stk) { pop @stk; pop @mark } @br = () }
                    elsif ($op eq 'set')      { if (@stk) { $stk[-1] = $entry } else { push @stk, $entry; push @mark, $run0 } }
                    elsif ($op eq 'pushnext') { push @pend, $entry }
                }
                $pos = $mend; $hit = 1; last;
            }
            unless ($hit) {
                push_run(\@out, $st->{default} // '', 1);
                if ($track) { my $c = substr($line, $pos, 1); if ($c =~ /\S/) { $ctx->{prev_txt} = $c; $ctx->{prev_cls} = '' } }
                $pos++;
            }
        }
        elsif ($kind eq 'delim') {                   # cita abierta en lineas anteriores: qw( ... )
            my $open = substr($arg, 0, 1);
            my ($depth, $dcls) = split /,/, substr($arg, 1), 2;
            my ($e, $d2) = scan_delim_ex($line, $pos, $open, $depth);
            if (defined $e) {
                push_run(\@out, $dcls, $e - $pos); $pos = $e;
                if ($dcls eq 'regex') { my $f = $pos; $f++ while $f < $len && substr($line, $f, 1) =~ /[a-z]/; push_run(\@out, 'regex', $f - $pos); $pos = $f }
                pop @stk; pop @mark;
            } else {
                push_run(\@out, $dcls, $len - $pos);
                $stk[-1] = "delim:$open$d2,$dcls"; $pos = $len;
            }
        }
        elsif ($kind eq 'string') {
            pos($line) = $pos;
            if ($line =~ $st->{re}) {
                my $body = ($+{body} // '') . ($+{cont} // ''); my $term = $+{term}; my $e = $+[0];
                split_runs($body, $st->{class}, $st->{split}, \@out) if length $body;
                if (defined $term && length $term) {
                    push_run(\@out, $st->{tclass} // $st->{class}, length $term);
                    pop @stk; pop @mark;
                } elsif ($st->{single}) {
                    my $from = $mark[-1] // 0;
                    for (my $i = $from * 2; $i < @out; $i += 2) { $out[$i] = 'unterminated' }
                    pop @stk; pop @mark;
                }
                $pos = $e > $pos ? $e : $len;
                $ctx->{prev_cls} = $st->{class}; $ctx->{prev_txt} = '"' if $track;
            } else { $pos = $len }
        }
        else {                                                   # lines
            my $r = $st->{ends} ? $st->{ends}->($arg, $line) : 0;
            if ($r == 2) { pop @stk; pop @mark; next }
            push_run(\@out, $r == 1 ? ($st->{tclass} // $st->{class}) : $st->{class}, $len - $pos);
            $pos = $len;
            if ($r == 1) { pop @stk; pop @mark }
        }
    }

    while (@stk) {
        my ($sname) = split /:/, $stk[-1], 2;
        last unless ($cs->{$sname} && ($cs->{$sname}{eol} // '') eq 'pop');
        pop @stk; pop @mark;
    }
    push @stk, @pend;
    return (\@out, join("\x1f", @stk) . "\x1e" . join('', @br));
}

}  # Syn::Lexer

# ----------------------------------------------------------------------
# Syn::Lang: registro de perfiles y deteccion del lenguaje.
#   Syn::Lang::register({ name, title, exts => [...], names => [...], shebang => qr//,
#                         comment => [prefijo, sufijo], pairs => '()[]{}"\'', track => 1,
#                         states => { root => [...], otro => {kind => 'string', ...} } })
# ----------------------------------------------------------------------
{
package Syn::Lang;

my %PROFILES;           # nombre => perfil
my %BY_EXT;             # extension (minuscula) => nombre
my %BY_NAME;            # nombre de archivo (minuscula) => nombre
our %ASSOC;             # asociaciones del usuario: clave (minuscula) => nombre
our @ORDER;

*kw             = \&Syn::Lexer::kw;
*rest_comment   = \&Syn::Lexer::rest_comment;
*quoted_scanner = \&Syn::Lexer::quoted_scanner;
*value_before   = \&Syn::Lexer::value_before;
*at_line_start  = \&Syn::Lexer::at_line_start;
*scan_delim     = \&Syn::Lexer::scan_delim;

sub register {
    my ($p) = @_;
    my $n = $p->{name} or die "Perfil de sintaxis sin nombre\n";
    $p->{title} //= $n;
    $PROFILES{$n} = $p;
    push @ORDER, $n unless grep { $_ eq $n } @ORDER;
    $BY_EXT{ lc $_ }  = $n for @{ $p->{exts}  || [] };
    $BY_NAME{ lc $_ } = $n for @{ $p->{names} || [] };
    delete $p->{cstates};
    return $p;
}

# Copia los estados de otro perfil con un prefijo (para incrustar JS/CSS en HTML).
sub import_states {
    my ($into, $from, $prefix) = @_;
    my $src = $PROFILES{$from}{states};
    for my $n (keys %$src) {
        my $s = $src->{$n};
        my $copy = ref $s eq 'ARRAY' ? [ map { _prefixed($_, $prefix) } @$s ] : { %$s };
        $into->{states}{ $prefix . $n } = $copy;
    }
}
sub _prefixed {
    my ($r, $prefix) = @_;
    my @r = @$r;
    $r[2] =~ s/^(#(?:push|set|pushnext):)/$1$prefix/ if defined $r[2];
    return \@r;
}

sub get      { return $PROFILES{ $_[0] // '' } }
sub names    { return @ORDER }
sub profile_or_plain { return $PROFILES{ $_[0] // '' } || $PROFILES{plain} }

sub associate {
    my ($lang, @keys) = @_;
    $ASSOC{ lc $_ } = $lang for grep { length } @keys;
}

sub detect {
    my ($filename, $first) = @_;
    $filename //= '';
    my $base = $filename; $base =~ s{.*/}{};
    my $lb = lc $base;
    return profile_or_plain($ASSOC{$lb}) if $ASSOC{$lb} && $PROFILES{ $ASSOC{$lb} };
    my ($ext) = $lb =~ /\.([^.]+)$/;
    if (defined $ext) {
        return $PROFILES{ $ASSOC{".$ext"} } if $ASSOC{".$ext"} && $PROFILES{ $ASSOC{".$ext"} };
        return $PROFILES{ $ASSOC{$ext} }    if $ASSOC{$ext} && $PROFILES{ $ASSOC{$ext} };
    }
    return $PROFILES{ $BY_NAME{$lb} } if $BY_NAME{$lb};
    return $PROFILES{ $BY_EXT{$ext} } if defined $ext && $BY_EXT{$ext};
    if (defined $first && $first =~ /^#!/) {
        for my $n (@ORDER) { my $re = $PROFILES{$n}{shebang}; return $PROFILES{$n} if $re && $first =~ $re }
    }
    return $PROFILES{generic};
}

# ----------------------------------------------------------------------
# Piezas comunes de los perfiles
# ----------------------------------------------------------------------
my $URLR  = $Syn::Lexer::URL;
my $PATHR = $Syn::Lexer::PATH;
my $NUMR  = $Syn::Lexer::NUM;
my $BOOL  = qr/\b(?:true|false)\b/;

# ======================================================================
# PERL
# ======================================================================
{
    my %pre = map { $_ => 1 } qw(split grep map join push unshift if unless while until and or not xor return print say
                                  x lt gt le ge eq ne cmp when die warn);
    my $kw = kw(qw(if elsif else unless while until for foreach do last next redo goto return my our local state sub
                   use no package require BEGIN END INIT CHECK UNITCHECK and or not xor eq ne lt gt le ge cmp
                   given when default continue wantarray));
    my $bi = kw(qw(print printf say push pop shift unshift splice map grep sort reverse join split keys values each
                   delete exists defined die warn eval open close binmode chomp chop chr ord lc uc lcfirst ucfirst
                   length substr index rindex sprintf abs int sqrt hex oct rand srand time localtime gmtime sleep
                   exit ref bless scalar undef read seek tell eof opendir readdir closedir mkdir rmdir unlink rename
                   stat lstat chdir chmod chown glob select sysopen sysread syswrite pack unpack lock local sprintf
                   printf exec system fork wait waitpid kill require atan2 cos sin exp log study pos quotemeta
                   fileno flock truncate utime link symlink readlink umask caller sprintf format write));
    my $const = qr/\b(?:__PACKAGE__|__FILE__|__LINE__|STDIN|STDOUT|STDERR|ARGV|ENV|INC|undef)\b|\b[A-Z][A-Z0-9_]{2,}\b(?!\s*=>)/;
    my $heredoc_end = sub {
        my ($arg, $line) = @_;
        my $indent = $arg =~ s/^[~-]// ? 1 : 0;
        return ($indent ? $line =~ /^\s*\Q$arg\E\s*$/ : $line =~ /^\Q$arg\E\s*$/) ? 1 : 0;
    };

    my $quotelike = sub {
        my ($ctx, $pos, $op) = @_;
        my $s = $ctx->{line}; my $n = length $s; my $i = $pos + length($op);
        my $wsl = 0; while ($i < $n && substr($s, $i, 1) =~ /[ \t]/) { $i++; $wsl++ }
        return undef if $i >= $n;
        my $d = substr($s, $i, 1);
        return undef if $wsl && $d eq '#';
        my $e1 = scan_delim($s, $i + 1, $d);
        unless (defined $e1) {                    # qw( ... ) abierto: continua en las lineas siguientes
            return undef unless $d =~ /[\(\[\{<]/ && ($op eq 'qw' || $op eq 'q' || $op eq 'qq' || $op eq 'qr');
            my (undef, $left) = Syn::Lexer::scan_delim_ex($s, $i + 1, $d, 1);
            my $cl = $op eq 'qr' ? 'regex' : 'string';
            $ctx->{push} = "delim:$d$left,$cl";
            my @r = ('keyword', length $op); push @r, '', $wsl if $wsl; push @r, $cl, $n - $i;
            return \@r;
        }
        my $strlike = $op eq 'q' || $op eq 'qq' || $op eq 'qw';
        my @r = ('keyword', length $op);
        push @r, '', $wsl if $wsl;
        push @r, ($strlike ? 'string' : 'regex'), $e1 - $i;
        my $end = $e1;
        if ($op eq 's' || $op eq 'tr' || $op eq 'y') {
            my $e2;
            if ($d =~ /[\(\[\{<]/) {
                my $j = $e1; my $w2 = 0; while ($j < $n && substr($s, $j, 1) =~ /\s/) { $j++; $w2++ }
                return undef if $j >= $n;
                $e2 = scan_delim($s, $j + 1, substr($s, $j, 1)); return undef unless defined $e2;
                push @r, '', $w2 if $w2; push @r, 'string', $e2 - $j;
            } else {
                $e2 = scan_delim($s, $e1, $d); return undef unless defined $e2;
                push @r, 'string', $e2 - $e1;
            }
            $end = $e2;
        }
        unless ($strlike) { my $f = $end; $f++ while $f < $n && substr($s, $f, 1) =~ /[a-z]/; push @r, 'regex', $f - $end if $f > $end; }
        return \@r;
    };
    my $regex_lit = sub {
        my ($ctx, $pos) = @_; my $s = $ctx->{line};
        my $e = scan_delim($s, $pos + 1, '/'); return undef unless defined $e;
        my $f = $e; $f++ while $f < length($s) && substr($s, $f, 1) =~ /[a-z]/;
        return ['regex', $f - $pos];
    };
    my $nv = sub { !value_before($_[0], \%pre) };

    register({
        name => 'perl', title => 'Perl', exts => [qw(pl pm t psgi cgi plx)], names => [], comment => ['#', ''],
        shebang => qr/^#!.*\bperl/, track => 1, pairs => q{()[]{}"'`},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr/#!.*/, 'meta', undef, sub { $_[0]{pos} == 0 }],
                [qr/=(?!cut\b)[a-zA-Z]\w*.*/s, 'pod', '#pushnext:pod', sub { $_[0]{pos} == 0 }],
                [qr/__(?:END|DATA)__\s*$/, 'constant', '#pushnext:afterend', sub { at_line_start($_[0]) }],
                [qr/#/, rest_comment('comment')],
                [qr/<<(~?)(?:"([^"\n]+)"|'([^'\n]+)'|([A-Za-z_]\w*))(?!\w*\()/, 'operator', '#pushnext:heredoc=1,2,3,4', sub { substr($_[0]{line}, $_[0]{pos} + 2, 1) !~ /[\s=]/ }],
                [qr/(?<![\w\$\@%&>:{-])(q[qwr]?|m|tr|y|s)\b(?![ \t]*(?:=>|[,;)}=]|\z))(?=[ \t]*[^\w\s])/, $quotelike],
                [qr{/}, $regex_lit, undef, $nv],
                [qr/"/, 'string', '#push:dq'],
                [qr/'/, 'string', '#push:sq'],
                [qr/`/, 'string', '#push:bt'],
                [qr/\$\{\^?\w+\}/, 'variable'],
                [qr/(?:\$#|[\$\@])\$*(?=\{)/, 'variable'],
                [qr/\$#?\$*[A-Za-z_]\w*(?:::\w+)*/, 'variable'],
                [qr/\@\$*[A-Za-z_]\w*(?:::\w+)*/, 'variable'],
                [qr/\$(?:[0-9]+|\^\w|[&!\@\/\\,;.\$])/, 'variable'],
                [qr/[%&]\$*(?=\{)/, 'variable', undef, $nv],
                [qr/[%&]\$*[A-Za-z_]\w*(?:::\w+)*/, 'variable', undef, $nv],
                [qr/\b(sub)(\s+)([A-Za-z_][\w:']*)/, ['keyword', '', 'funcdef']],
                [qr/\b(package|use|no|require)(\s+)([A-Za-z_]\w*(?:::\w+)*)/, ['keyword', '', 'type']],
                [qr/\b[A-Za-z_]\w*(?=\s*=>)/, 'key'],
                [qr/(?<=[\w\]\}>]\{)-?[A-Za-z_]\w*(?=\})/, 'key'],
                [$kw, 'keyword'],
                [$bi, 'builtin'],
                [$const, 'constant'],
                [$BOOL, 'boolean'],
                [qr/\b[A-Za-z_]\w*(?:::\w+)*(?=\s*->)/, 'type'],
                [qr/\b[A-Za-z_]\w*(?:::\w+)*(?=\s*\()/, 'function'],
                [$NUMR, 'number'],
                [qr/<=>|\*\*=?|\|\|=?|&&=?|\/\/=?|=~|!~|\.\.\.?|=>|->|<<=?|>>=?|[-+*\/%.x|&^]=|==|!=|<=|>=|\+\+|--|[=!<>+\-*\/%&|^~?\\]/, 'operator'],
                [qr/[;,.:]/, 'separator'],
                [qr/[()\[\]{}]/, '#bracket'],
                [qr/[A-Za-z_]\w*/, ''],
            ],
            dq => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'dq' },
            sq => { kind => 'string', term => qr/'/, escape => 1, class => 'string', split => 'sq' },
            bt => { kind => 'string', term => qr/`/, escape => 1, class => 'string', split => 'dq' },
            pod => { kind => 'lines', class => 'pod', ends => sub { $_[1] =~ /^=cut\b/ ? 1 : 0 } },
            afterend => { kind => 'lines', class => 'comment', ends => sub { 0 } },
            heredoc => { kind => 'lines', class => 'string', tclass => 'constant', ends => $heredoc_end },
            delim => { kind => 'delim' },
        },
    });
}

# ======================================================================
# BASH / SHELL
# ======================================================================
{
    my $kw = kw(qw(if then elif else fi for while until do done case esac in function select time coproc));
    my $bi = kw(qw(echo printf read cd pwd export local declare typeset readonly unset set shift exit return source alias
                   unalias eval exec trap test kill wait jobs bg fg getopts let type hash ulimit umask command builtin
                   enable help history popd pushd dirs mapfile readarray shopt bind compgen complete));
    my $heredoc_end = sub {
        my ($arg, $line) = @_;
        my $indent = $arg =~ s/^[~-]// ? 1 : 0;
        return ($indent ? $line =~ /^\s*\Q$arg\E\s*$/ : $line =~ /^\Q$arg\E\s*$/) ? 1 : 0;
    };
    register({
        name => 'bash', title => 'Bash / Shell', exts => [qw(sh bash zsh ksh bats ebuild)], comment => ['#', ''],
        names => [qw(.bashrc .bash_profile .bash_aliases .bash_logout .profile .zshrc .zprofile .zshenv .xinitrc .xsession
                     .xprofile pkgbuild .envrc)],
        shebang => qr{^#!.*\b(?:ba|z|k|da|a)?sh\b}, pairs => q{()[]{}"'`},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr/#!.*/, 'meta', undef, sub { $_[0]{pos} == 0 }],
                [qr/(?<![^\s;|&(])#/, rest_comment('comment')],
                [qr/<<(-?)\s*(?:"([^"\n]+)"|'([^'\n]+)'|\\?([A-Za-z_]\w*))/, 'operator', '#pushnext:heredoc=1,2,3,4', sub { substr($_[0]{line}, $_[0]{pos} + 2, 1) ne '<' }],
                [qr/<<</, 'operator'],
                [qr/\$'/, 'string', '#push:ansic'],
                [qr/"/, 'string', '#push:dq'],
                [qr/'/, 'string', '#push:sq'],
                [qr/`/, 'string', '#push:bt'],
                [qr/\$(?:\{[^}\n]*\}|[A-Za-z_]\w*|[0-9\@*#?\$!-])/, 'variable'],
                [qr/\$(?=\()/, 'variable'],
                [qr/(?<![\w\$.-])[A-Za-z_]\w*(?=\+?=)/, 'variable'],
                [qr/\b(function)(\s+)([A-Za-z_][\w.:-]*)/, ['keyword', '', 'funcdef']],
                [qr/[A-Za-z_][\w.:-]*(?=\s*\(\s*\))/, 'funcdef', undef, sub { at_line_start($_[0]) }],
                [qr/\(?[^()\s|;&<>'"`\$]+(?:\|[^()\s|;&<>'"`\$]+)*\)(?=\s|$)/, 'separator', undef,
                    sub { at_line_start($_[0]) && (!@{ $_[0]{br} } || $_[0]{br}[-1] ne '(') }],
                [qr/\[\[|\]\]/, 'keyword'],
                [$kw, 'keyword'],
                [qr/(?<![\w.-])(?:true|false)(?![\w.-])/, 'boolean'],
                [$bi, 'builtin'],
                [qr/(?<!\S)--(?!\S)/, 'operator'],
                [qr/(?<!\S)--?[A-Za-z0-9][\w-]*/, 'attribute'],
                [$URLR, 'url'],
                [$PATHR, 'path'],
                [qr/\\./s, 'escape'],
                [qr/(?<![\w.\$-])\d+(?![\w.])/, 'number'],
                [qr/&&|\|\||;;&?|&>>?|>>|<<|>&|<&|[|&<>=!]/, 'operator'],
                [qr/[;,]/, 'separator'],
                [qr/[()\[\]{}]/, '#bracket'],
                [qr/[A-Za-z_][\w.-]*/, ''],
            ],
            dq => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'sh' },
            sq => { kind => 'string', term => qr/'/, escape => 0, class => 'string', split => 'plain' },
            ansic => { kind => 'string', term => qr/'/, escape => 1, class => 'string', split => 'esc' },
            bt => { kind => 'string', term => qr/`/, escape => 1, class => 'string', split => 'sh' },
            heredoc => { kind => 'lines', class => 'string', tclass => 'constant', ends => $heredoc_end },
        },
    });
}

# ======================================================================
# PYTHON
# ======================================================================
{
    my $kw = kw(qw(and as assert async await break class continue def del elif else except finally for from global if
                   import in is lambda nonlocal not or pass raise return try while with yield match case));
    my $bi = kw(qw(print len range str int float list dict set tuple bool open input type isinstance issubclass super
                   enumerate zip map filter sorted reversed sum min max abs any all repr format getattr setattr hasattr
                   delattr iter next id hash chr ord hex bin oct round divmod bytes bytearray object property
                   staticmethod classmethod callable vars dir globals locals exec eval compile slice frozenset
                   memoryview complex self cls Exception ValueError TypeError KeyError IndexError RuntimeError
                   OSError IOError AttributeError ImportError StopIteration NotImplementedError));
    register({
        name => 'python', title => 'Python', exts => [qw(py pyw pyi pyx)], comment => ['#', ''], names => ['sconstruct'],
        shebang => qr/^#!.*\bpython/, track => 0, pairs => q{()[]{}"'},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr/#/, rest_comment('comment')],
                [qr/(?<![\w.])(?i:f|fr|rf)"""/, 'string', '#push:fdq3'],
                [qr/(?<![\w.])(?i:f|fr|rf)'''/, 'string', '#push:fsq3'],
                [qr/(?<![\w.])(?i:[rbu]|br|rb)?"""/, 'string', '#push:dq3'],
                [qr/(?<![\w.])(?i:[rbu]|br|rb)?'''/, 'string', '#push:sq3'],
                [qr/(?<![\w.])(?i:f|fr|rf)"/, 'string', '#push:fdq'],
                [qr/(?<![\w.])(?i:f|fr|rf)'/, 'string', '#push:fsq'],
                [qr/(?<![\w.])(?i:[rbu]|br|rb)?"/, 'string', '#push:dq'],
                [qr/(?<![\w.])(?i:[rbu]|br|rb)?'/, 'string', '#push:sq'],
                [qr/@[A-Za-z_][\w.]*/, 'meta', undef, sub { at_line_start($_[0]) }],
                [qr/\b(def)(\s+)([A-Za-z_]\w*)/, ['keyword', '', 'funcdef']],
                [qr/\b(class)(\s+)([A-Za-z_]\w*)/, ['keyword', '', 'type']],
                [qr/\b(import|from)(\s+)([A-Za-z_][\w.]*)/, ['keyword', '', 'type']],
                [qr/\b(?:True|False)\b/, 'boolean'],
                [qr/\b(?:None|NotImplemented|Ellipsis|__name__|__file__|__main__)\b|\.\.\./, 'constant'],
                [$kw, 'keyword'],
                [$bi, 'builtin'],
                [qr/\b[A-Z][A-Za-z0-9_]*(?=\s*\()/, 'type'],
                [qr/\b[A-Za-z_]\w*(?=\s*\()/, 'function'],
                [qr/(?<![\w.])(?:0[xX][\da-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?[jJ]?|\.\d[\d_]*(?:[eE][+-]?\d+)?[jJ]?)(?!\w)/, 'number'],
                [qr/\*\*=?|\/\/=?|<<=?|>>=?|->|:=|[-+*\/%\@&|^<>!=]=?|~/, 'operator'],
                [qr/[;,.:]/, 'separator'],
                [qr/[()\[\]{}]/, '#bracket'],
                [qr/[A-Za-z_]\w*/, ''],
            ],
            dq  => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'str', single => 1 },
            sq  => { kind => 'string', term => qr/'/, escape => 1, class => 'string', split => 'str', single => 1 },
            fdq => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'pyf', single => 1 },
            fsq => { kind => 'string', term => qr/'/, escape => 1, class => 'string', split => 'pyf', single => 1 },
            dq3  => { kind => 'string', term => qr/"""/, escape => 1, class => 'string', split => 'str' },
            sq3  => { kind => 'string', term => qr/'''/, escape => 1, class => 'string', split => 'str' },
            fdq3 => { kind => 'string', term => qr/"""/, escape => 1, class => 'string', split => 'pyf' },
            fsq3 => { kind => 'string', term => qr/'''/, escape => 1, class => 'string', split => 'pyf' },
        },
    });
}


# ======================================================================
# JAVASCRIPT / TYPESCRIPT
# ======================================================================
{
    my %pre = map { $_ => 1 } qw(return typeof case in of delete void throw new instanceof yield await do else);
    my @kw = qw(const let var function class extends return if else for while do switch case break continue default
                new delete typeof instanceof in of void yield async await import export from as try catch finally
                throw this super static get set with debugger);
    my @ts = qw(interface type enum implements namespace declare readonly abstract private public protected keyof
                is infer satisfies module);
    my @tstypes = qw(string number boolean any unknown never object symbol bigint);
    my $bi = kw(qw(console Math JSON Object Array Promise Map Set WeakMap WeakSet Symbol Date RegExp Error document window
                   require module exports process Buffer parseInt parseFloat isNaN isFinite setTimeout setInterval
                   clearTimeout clearInterval fetch globalThis Number String Boolean));
    my $regex_lit = sub {
        my ($ctx, $pos) = @_; my $s = $ctx->{line}; my $n = length $s; my $i = $pos + 1;
        while ($i < $n) {
            my $c = substr($s, $i, 1);
            if    ($c eq '\\') { $i += 2; next }
            elsif ($c eq '[')  { $i++; while ($i < $n && substr($s, $i, 1) ne ']') { $i += substr($s, $i, 1) eq '\\' ? 2 : 1 } }
            elsif ($c eq '/')  { $i++; $i++ while $i < $n && substr($s, $i, 1) =~ /[a-z]/; return ['regex', $i - $pos] }
            $i++;
        }
        return undef;
    };
    my $nv = sub { !value_before($_[0], \%pre) };
    my $mk = sub {
        my ($ts) = @_;
        my $kws = kw(@kw, $ts ? @ts : ());
        my @rules = (
            [qr/\s+/, ''],
            [qr/#!.*/, 'meta', undef, sub { $_[0]{pos} == 0 }],
            [qr{//}, rest_comment('comment')],
            [qr{/\*}, 'comment', '#push:bcomment'],
            [qr/"/, 'string', '#push:dq'],
            [qr/'/, 'string', '#push:sq'],
            [qr/`/, 'string', '#push:tpl'],
            [qr{/}, $regex_lit, undef, $nv],
            [qr/\b(function)(\s*\*?\s*)([A-Za-z_\$][\w\$]*)/, ['keyword', '', 'funcdef']],
            [qr/\b(class|extends|new|implements)(\s+)([A-Za-z_\$][\w\$.]*)/, ['keyword', '', 'type']],
            [qr/\b[A-Za-z_\$][\w\$]*(?=\s*:)/, 'key', undef, sub { $_[0]{prev_txt} =~ /^[{,]$/ }],
            [$BOOL, 'boolean'],
            [qr/\b(?:null|undefined|NaN|Infinity)\b/, 'constant'],
            [$kws, 'keyword'],
            ($ts ? ([kw(@tstypes), 'type']) : ()),
            [$bi, 'builtin'],
            [qr/\b[A-Z][\w\$]*(?=\s*\()/, 'type'],
            [qr/[A-Za-z_\$][\w\$]*(?=\s*\()/, 'function'],
            [qr/(?<![\w.\$])(?:0[xX][\da-fA-F_]+n?|0[bB][01_]+n?|0[oO][0-7_]+n?|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?n?|\.\d[\d_]*(?:[eE][+-]?\d+)?)(?![\w\$])/, 'number'],
            [qr/=>|===|!==|\*\*=?|\?\?=?|\?\.(?!\d)|&&=?|\|\|=?|<<=?|>>>?=?|\.\.\.|\+\+|--|[-+*\/%&|^<>!=]=?|~|\?/, 'operator'],
            [qr/[;,.:]/, 'separator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_\$][\w\$]*/, ''],
        );
        return {
            comment => ['//', ''], track => 1, pairs => q{()[]{}"'`},
            states => {
                root => \@rules,
                bcomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
                dq  => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'str', single => 1 },
                sq  => { kind => 'string', term => qr/'/, escape => 1, class => 'string', split => 'str', single => 1 },
                tpl => { kind => 'string', term => qr/`/, escape => 1, class => 'string', split => 'tpl' },
            },
        };
    };
    register({ name => 'javascript', title => 'JavaScript', exts => [qw(js mjs cjs jsx)], shebang => qr/^#!.*\bnode/, %{ $mk->(0) } });
    register({ name => 'typescript', title => 'TypeScript', exts => [qw(ts tsx mts cts)], %{ $mk->(1) } });
}

# ======================================================================
# JSON (admite comentarios, como JSONC)
# ======================================================================
register({
    name => 'json', title => 'JSON', exts => [qw(json jsonc json5 geojson webmanifest ipynb)], names => [qw(.babelrc .eslintrc)],
    comment => ['//', ''], pairs => q{()[]{}"},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr{//}, rest_comment('comment')],
            [qr{/\*}, 'comment', '#push:bcomment'],
            [qr/"(?=(?:\\.|[^"\\\n])*"\s*:)/, 'key', '#push:jkey'],
            [qr/"/, 'string', '#push:jstr'],
            [qr/-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/, 'number'],
            [qr/\b(?:true|false)\b/, 'boolean'],
            [qr/\bnull\b/, 'constant'],
            [qr/[,:]/, 'separator'],
            [qr/[\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_]\w*|[^\s]/, 'error'],
        ],
        bcomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
        jkey => { kind => 'string', term => qr/"/, escape => 1, class => 'key', split => 'esc', single => 1 },
        jstr => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'str', single => 1 },
    },
});

# ======================================================================
# YAML
# ======================================================================
register({
    name => 'yaml', title => 'YAML', exts => [qw(yml yaml)], comment => ['#', ''], track => 1, pairs => q{()[]{}"'},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/(?:---|\.\.\.)(?=\s|$)/, 'meta', undef, sub { $_[0]{pos} == 0 }],
            [qr/%\w+.*/, 'meta', undef, sub { $_[0]{pos} == 0 }],
            [qr/(?<![^\s])#/, rest_comment('comment')],
            [qr/-(?=\s|$)/, 'separator'],
            [qr/(?:"(?:\\.|[^"\\])*"|'(?:[^']|'')*'|[^\s#:\[\]{},&*!|>'"%\@`-][^#:,\[\]{}]*?|-[^\s#:][^#:,\[\]{}]*?)(?=\s*:(?:\s|$))/, 'key',
                undef, sub { $_[0]{prev_txt} eq '' || $_[0]{prev_txt} =~ /^[-{,?]$/ }],
            [qr/:(?=\s|$)/, 'operator'],
            [qr/[&*][\w.-]+/, 'variable'],
            [qr/![\w!<>:\/.-]*/, 'meta'],
            [qr/[|>][+-]?\d*(?=[ \t]*(?:#.*)?$)/, 'operator', '#pushnext:yblock=@indent', sub { $_[0]{prev_txt} =~ /^[:-]$/ }],
            [qr/"/, 'string', '#push:ydq'],
            [qr/'/, 'string', '#push:ysq'],
            [qr/(?i:true|false|yes|no|on|off)(?=\s*(?:#.*)?$|[\s,\]}])/, 'boolean', undef, sub { 1 }],
            [qr/(?:null|Null|NULL|~)(?=\s*(?:#.*)?$|[\s,\]}])/, 'constant'],
            [qr/[-+]?(?:\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?|\.inf|\.nan|0x[\da-fA-F]+)(?=\s*(?:#.*)?$|[\s,\]}])/, 'number'],
            [$URLR, 'url'],
            [$PATHR, 'path'],
            [qr/,/, 'separator'],
            [qr/[\[\]{}]/, '#bracket'],
            [qr/[^\s#,\[\]{}:"'&*!|>%]+/, ''],
        ],
        ydq => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'ymlq', single => 1 },
        ysq => { kind => 'string', term => qr/'/, escape => 'double', class => 'string', split => 'plain', single => 1 },
        yblock => { kind => 'lines', class => 'string', ends => sub {
            my ($arg, $line) = @_;
            return 0 unless $line =~ /\S/;
            my ($ind) = $line =~ /^(\s*)/;
            return length($ind) > $arg ? 0 : 2;
        } },
    },
});

# ======================================================================
# TOML
# ======================================================================
{
    my $key = qr/(?:[A-Za-z0-9_-]+|"[^"\n]*"|'[^'\n]*')/;
    register({
        name => 'toml', title => 'TOML', exts => [qw(toml)], names => [qw(cargo.lock pipfile poetry.lock)], comment => ['#', ''], track => 1,
        pairs => q{()[]{}"'},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr/(\s*)(\[\[?[^\]\n]+\]\]?)/, ['', 'section'], undef, sub { $_[0]{pos} == 0 }],
                [qr/#/, rest_comment('comment')],
                [qr/$key(?:\s*\.\s*$key)*(?=\s*=)/, 'key', undef, sub { $_[0]{prev_txt} eq '' || $_[0]{prev_txt} =~ /^[{,]$/ }],
                [qr/=/, 'operator'],
                [qr/"""/, 'string', '#push:tdq'],
                [qr/'''/, 'string', '#push:tsq'],
                [qr/"/, 'string', '#push:dq'],
                [qr/'/, 'string', '#push:sq'],
                [qr/\d{4}-\d{2}-\d{2}(?:[Tt ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:[Zz]|[+-]\d{2}:\d{2})?)?|\d{2}:\d{2}:\d{2}(?:\.\d+)?/, 'number'],
                [qr/[-+]?(?:inf|nan)\b/, 'constant'],
                [$BOOL, 'boolean'],
                [qr/(?<![\w.])[-+]?(?:0[xX][\da-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?)(?!\w)/, 'number'],
                [qr/,/, 'separator'],
                [qr/[\[\]{}]/, '#bracket'],
                [qr/[A-Za-z_][\w-]*/, ''],
            ],
            tdq => { kind => 'string', term => qr/"""/, escape => 1, class => 'string', split => 'str' },
            tsq => { kind => 'string', term => qr/'''/, escape => 0, class => 'string', split => 'plain' },
            dq  => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'str', single => 1 },
            sq  => { kind => 'string', term => qr/'/, escape => 0, class => 'string', split => 'plain', single => 1 },
        },
    });
}

# ======================================================================
# INI / archivos de configuracion (jgmenu.conf, .desktop, .gitconfig ...)
# ======================================================================
register({
    name => 'ini', title => 'INI / Config', exts => [qw(ini conf cfg cnf desktop service timer socket properties repo
                                                        theme rc directory)],
    names => [qw(.gitconfig .editorconfig .gitmodules .npmrc fstab)], comment => ['#', ''], pairs => q{()[]{}"'},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/(\s*)(\[[^\]\n]*\])/, ['', 'section'], undef, sub { $_[0]{pos} == 0 }],
            [qr/[#;]/, rest_comment('comment'), undef, sub { at_line_start($_[0]) }],
            [qr/@[\w.-]+/, 'meta', undef, sub { at_line_start($_[0]) }],
            [qr/[^=\s#;@\[][^=\n]*?(?=[ \t]*=)/, 'key', undef, sub { at_line_start($_[0]) }],
            [qr/=/, 'operator'],
            [qr/"/, quoted_scanner('string', 'str')],
            [qr/'/, quoted_scanner('string', 'sq')],
            [$URLR, 'url'],
            [$PATHR, 'path'],
            [qr/\{[A-Za-z_]\w*\}|\$\{?\w+\}?|%[A-Za-z]/, 'variable'],
            [qr/(?<![\w.-])(?i:true|false|yes|no|on|off)(?![\w.-])/, 'boolean'],
            [qr/(?<![\w.-])(?:\d+(?:\.\d+)?)(?![\w.-])/, 'number'],
            [qr/(?<!\S)--?[A-Za-z][\w-]*/, 'attribute'],
            [qr/\|/, 'operator'],
            [qr/[;,:]/, 'separator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[\w.+-]+/, ''],
        ],
    },
});


# ======================================================================
# FAMILIA C: C, C++, Java, Go, Rust (un solo constructor, tablas de palabras)
# ======================================================================
{
    my $mk = sub {
        my (%o) = @_;
        my $kws    = kw(@{ $o{kw} });
        my $types  = kw(@{ $o{types} });
        my $consts = kw(@{ $o{consts} || ['NULL'] });
        my @rules = (
            [qr/\s+/, ''],
            [qr{//}, rest_comment('comment')],
            [qr{/\*}, 'comment', '#push:bcomment'],
            ($o{preproc} ? (
                [qr/(#\s*include)(\s*)(<[^>\n]+>)/, ['meta', '', 'string'], undef, sub { at_line_start($_[0]) }],
                [qr/#\s*\w+/, 'meta', undef, sub { at_line_start($_[0]) }]) : ()),
            ($o{rust} ? ([qr/#!?\[[^\]\n]*\]/, 'meta'], [qr/'[A-Za-z_]\w*(?!')/, 'type']) : ()),
            ($o{annot} ? ([qr/\@[A-Za-z_]\w*/, 'meta']) : ()),
            ($o{textblock} ? ([qr/"""/, 'string', '#push:tb']) : ()),
            [qr/"/, 'string', '#push:dq'],
            ($o{backtick} ? ([qr/`/, 'string', '#push:raw']) : ()),
            [qr/'/, quoted_scanner('string', 'str')],
            ($o{fn} ? ([qr/\b($o{fn})(\s+)([A-Za-z_]\w*)/, ['keyword', '', 'funcdef']]) : ()),
            [qr/\b(class|struct|enum|interface|trait|union|impl|type|namespace|record)(\s+)([A-Za-z_]\w*)/, ['keyword', '', 'type']],
            ($o{rust} ? ([qr/[A-Za-z_]\w*!(?=[(\[{])/, 'builtin']) : ()),
            [$BOOL, 'boolean'],
            [$consts, 'constant'],
            [$kws, 'keyword'],
            [$types, 'type'],
            [qr/\b[A-Z][A-Z0-9_]{2,}\b/, 'constant'],
            ($o{captype} ? ([qr/\b[A-Z][A-Za-z0-9_]*\b/, 'type']) : ()),
            [qr/[A-Za-z_]\w*(?=\s*\()/, 'function'],
            [qr/(?<![\w.])(?:0[xX][\da-fA-F_']+|0[bB][01_']+|\d[\d_']*(?:\.\d[\d_']*)?(?:[eE][+-]?\d+)?)(?:[uUlLfF]{1,3}|[iu](?:8|16|32|64|128|size)|f(?:32|64))?(?!\w)/, 'number'],
            [qr/->|=>|::|<<=?|>>=?|&&|\|\||\+\+|--|\.\.\.?=?|:=|[-+*\/%&|^<>!=]=?|~|\?/, 'operator'],
            [qr/[;,.:]/, 'separator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_]\w*/, ''],
        );
        my $p = {
            name => $o{name}, title => $o{title}, exts => $o{exts}, comment => ['//', ''], pairs => q{()[]{}"'},
            states => {
                root => \@rules,
                bcomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
                dq  => { kind => 'string', term => qr/"/, escape => 1, class => 'string', split => 'str', single => 1 },
                raw => { kind => 'string', term => qr/`/, escape => 0, class => 'string', split => 'str' },
                tb  => { kind => 'string', term => qr/"""/, escape => 1, class => 'string', split => 'str' },
            },
        };
        $p->{track} = 0;
        return register($p);
    };
    my @cwords = qw(if else for while do switch case default break continue return goto sizeof typedef struct union enum
                    static extern const volatile register inline auto restrict _Bool);
    my @ctypes = qw(int char float double void long short signed unsigned size_t ssize_t ptrdiff_t uint8_t uint16_t uint32_t
                    uint64_t int8_t int16_t int32_t int64_t uintptr_t intptr_t bool FILE wchar_t);
    $mk->(name => 'c', title => 'C', exts => [qw(c h)], preproc => 1, kw => \@cwords, types => \@ctypes, consts => [qw(NULL EOF)]);
    $mk->(name => 'cpp', title => 'C++', exts => [qw(cpp cc cxx hpp hh hxx ino)], preproc => 1, captype => 0,
          kw => [@cwords, qw(class namespace template typename using new delete this public private protected virtual override final
                             constexpr noexcept nullptr try catch throw operator friend explicit mutable static_cast dynamic_cast
                             reinterpret_cast const_cast decltype export concept requires co_await co_return co_yield)],
          types => [@ctypes, qw(string wstring vector map set unordered_map unordered_set list deque array pair tuple optional variant
                                unique_ptr shared_ptr weak_ptr function char8_t char16_t char32_t)],
          consts => [qw(NULL nullptr EOF)]);
    $mk->(name => 'java', title => 'Java', exts => [qw(java)], annot => 1, captype => 1, textblock => 1,
          kw => [qw(abstract assert break case catch class continue default do else enum extends final finally for if implements
                    import instanceof interface native new package private protected public return static strictfp super switch
                    synchronized this throw throws transient try volatile while var record sealed permits yield)],
          types => [qw(int long short byte char float double boolean void String Object Integer Long Double Boolean List Map Set)],
          consts => [qw(null)]);
    $mk->(name => 'go', title => 'Go', exts => [qw(go)], fn => 'func', backtick => 1, captype => 0,
          kw => [qw(break case chan const continue default defer else fallthrough for func go goto if import interface map package
                    range return select struct switch type var)],
          types => [qw(int int8 int16 int32 int64 uint uint8 uint16 uint32 uint64 uintptr float32 float64 complex64 complex128
                       string bool byte rune error any)],
          consts => [qw(nil iota)]);
    $mk->(name => 'rust', title => 'Rust', exts => [qw(rs)], fn => 'fn', rust => 1, captype => 1,
          kw => [qw(as async await break const continue crate dyn else enum extern fn for if impl in let loop match mod move mut
                    pub ref return self Self static struct super trait type unsafe use where while union)],
          types => [qw(i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f32 f64 bool char str String Vec Option Result Box)],
          consts => [qw(None Some Ok Err)]);
}

# ======================================================================
# SQL
# ======================================================================
{
    my $alt = sub { my @w = sort { length($b) <=> length($a) } @_; my $a = join '|', @w; return qr/\b(?:$a)\b/i };
    my $kw = $alt->(qw(select from where and or not in is null like between exists case when then else end as join inner left right
                       outer full cross on group by order having limit offset union all distinct insert into values update set
                       delete create alter drop table index view database schema primary key foreign references unique default
                       constraint check add column begin commit rollback transaction grant revoke with recursive over partition
                       asc desc if truncate returning using natural trigger procedure function replace explain analyze));
    my $ty = $alt->(qw(int integer bigint smallint tinyint serial varchar char text date time timestamp datetime boolean bool float
                       double decimal numeric real blob json jsonb uuid bytea));
    my $fn = $alt->(qw(count sum avg min max coalesce nullif cast concat length lower upper trim substring now round abs));
    register({
        name => 'sql', title => 'SQL', exts => [qw(sql psql mysql)], comment => ['--', ''], pairs => q{()[]"'`},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr/--/, rest_comment('comment')],
                [qr{/\*}, 'comment', '#push:bcomment'],
                [qr/'/, 'string', '#push:sq'],
                [qr/"/, 'key', '#push:dq'],
                [qr/`/, 'key', '#push:bt'],
                [qr/[\@:][A-Za-z_]\w*|\$\d+/, 'variable'],
                [qr/\b(?:true|false)\b/i, 'boolean'],
                [qr/\bnull\b/i, 'constant'],
                [$kw, 'keyword'],
                [$ty, 'type'],
                [$fn, 'builtin'],
                [qr/[A-Za-z_]\w*(?=\s*\()/, 'function'],
                [$NUMR, 'number'],
                [qr/<>|!=|<=|>=|\|\||::|[-+*\/%=<>]/, 'operator'],
                [qr/[;,.]/, 'separator'],
                [qr/[()\[\]]/, '#bracket'],
                [qr/[A-Za-z_]\w*/, ''],
            ],
            bcomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
            sq => { kind => 'string', term => qr/'/, escape => 'double', class => 'string', split => 'plain' },
            dq => { kind => 'string', term => qr/"/, escape => 'double', class => 'key', split => 'plain' },
            bt => { kind => 'string', term => qr/`/, escape => 0, class => 'key', split => 'plain' },
        },
    });
}

# ======================================================================
# DIFF / PATCH
# ======================================================================
register({
    name => 'diff', title => 'Diff', exts => [qw(diff patch rej)], comment => ['#', ''], pairs => '',
    states => {
        root => [
            [qr/(?:\+\+\+|---)(?:\s.*)?$/, 'meta', undef, sub { $_[0]{pos} == 0 }],
            [qr/(?:diff|index|new file|deleted file|similarity|rename|old mode|new mode|Binary files)\b.*/, 'meta', undef, sub { $_[0]{pos} == 0 }],
            [qr/@@.*/, 'section', undef, sub { $_[0]{pos} == 0 }],
            [qr/\+.*/, 'diff_add', undef, sub { $_[0]{pos} == 0 }],
            [qr/-.*/, 'diff_del', undef, sub { $_[0]{pos} == 0 }],
            [qr/.+/, ''],
        ],
    },
});

# ======================================================================
# MAKEFILE
# ======================================================================
register({
    name => 'makefile', title => 'Makefile', exts => [qw(mk mak)], names => [qw(makefile gnumakefile)], comment => ['#', ''],
    pairs => q{()[]{}"'},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/#/, rest_comment('comment')],
            [qr/(?:-?include|sinclude|ifn?eq|ifn?def|else|endif|define|endef|export|unexport|override|vpath)\b/, 'keyword', undef, sub { at_line_start($_[0]) }],
            [qr/[A-Za-z_][\w.-]*(?=\s*(?:[:?+!]?=|::=))/, 'key', undef, sub { at_line_start($_[0]) }],
            [qr/[^\s:=#\$][^:=#\n]*?(?=\s*:(?![:=]))/, 'funcdef', undef, sub { at_line_start($_[0]) && $_[0]{line} !~ /^\t/ }],
            [qr/\$\$/, 'escape'],
            [qr/\$(?:\([^)\n]*\)|\{[^}\n]*\}|[\@<^?*%+|])/, 'variable'],
            [qr/"/, quoted_scanner('string', 'str')],
            [qr/'/, quoted_scanner('string', 'sq')],
            [$URLR, 'url'],
            [$PATHR, 'path'],
            [$NUMR, 'number'],
            [qr/[:?+!]?=|::=|\||%/, 'operator'],
            [qr/[;,:]/, 'separator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_.][\w.-]*/, ''],
        ],
    },
});

# ======================================================================
# DOCKERFILE
# ======================================================================
register({
    name => 'dockerfile', title => 'Dockerfile', exts => [qw(dockerfile)], names => [qw(dockerfile containerfile)],
    comment => ['#', ''], pairs => q{()[]{}"'},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/#/, rest_comment('comment'), undef, sub { at_line_start($_[0]) }],
            [qr/(?i:from|run|cmd|label|maintainer|expose|env|add|copy|entrypoint|volume|user|workdir|arg|onbuild|stopsignal|healthcheck|shell)\b/, 'keyword', undef, sub { at_line_start($_[0]) }],
            [qr/\bAS\b/i, 'keyword'],
            [qr/"/, quoted_scanner('string', 'str')],
            [qr/'/, quoted_scanner('string', 'sq')],
            [qr/\$(?:\{[^}\n]*\}|\w+)/, 'variable'],
            [qr/(?<!\S)--[\w-]+/, 'attribute'],
            [$URLR, 'url'],
            [$PATHR, 'path'],
            [$NUMR, 'number'],
            [qr/\\$/, 'operator'],
            [qr/&&|\|\||[|&;<>=]/, 'operator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_][\w.-]*/, ''],
        ],
    },
});


# ======================================================================
# CSS
# ======================================================================
{
    my $decl_rules = [
        [qr/\s+/, ''],
        [qr{/\*}, 'comment', '#push:ccomment'],
        [qr/\}/, '#bracket', '#pop'],
        [qr/\{/, '#bracket', '#push:decl'],
        [qr/"/, quoted_scanner('string', 'str')],
        [qr/'/, quoted_scanner('string', 'sq')],
        [qr/--[\w-]+/, 'variable'],
        [qr/[A-Za-z-]+(?=\s*:)/, 'key', undef, sub { $_[0]{prev_txt} =~ /^(?:|;|\{|\}|\*\/)$/ }],
        [qr/\.[A-Za-z_-][\w-]*(?=[^;{}\n]*\{)/, 'type'],
        [qr/::?[A-Za-z-]+(?=[^;{}\n]*\{)/, 'builtin'],
        [qr/\[[^\]\n]*\](?=[^;{}\n]*\{)/, 'attribute'],
        [qr/#[A-Za-z_][\w-]*(?=[^;{}\n]*\{)/, 'constant'],
        [qr/!\s*important\b/i, 'keyword'],
        [qr/(url)(\()(\s*[^"')\s][^)]*?)(\))/, ['function', 'separator', 'url', 'separator']],
        [qr/#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})\b/, 'number'],
        [qr/(?<![\w.#-])[-+]?(?:\d*\.)?\d+(?:%|[a-zA-Z]+)?/, 'number'],
        [qr/[A-Za-z-]+(?=\()/, 'function'],
        [qr/[:;,]/, 'separator'],
        [qr/[>+~*\/=]/, 'operator'],
        [qr/[()\[\]]/, '#bracket'],
        [qr/[A-Za-z-]+/, ''],
    ];
    register({
        name => 'css', title => 'CSS', exts => [qw(css scss less)], comment => ['/*', ' */'], track => 1, pairs => q{()[]{}"'},
        states => {
            root => [
                [qr/\s+/, ''],
                [qr{/\*}, 'comment', '#push:ccomment'],
                [qr/\@[\w-]+/, 'keyword'],
                [qr/"/, quoted_scanner('string', 'str')],
                [qr/'/, quoted_scanner('string', 'sq')],
                [qr/\{/, '#bracket', '#push:decl'],
                [qr/\}/, '#bracket'],
                [qr/\.[A-Za-z_-][\w-]*/, 'type'],
                [qr/#[A-Za-z_][\w-]*/, 'constant'],
                [qr/::?[A-Za-z-]+/, 'builtin'],
                [qr/\[[^\]\n]*\]/, 'attribute'],
                [qr/(?<![\w.#-])[-+]?(?:\d*\.)?\d+(?:%|[a-zA-Z]+)?/, 'number'],
                [qr/\b(?:and|not|only|or)\b/, 'keyword'],
                [qr/[,;:]/, 'separator'],
                [qr/[>+~*=]/, 'operator'],
                [qr/[()\[\]]/, '#bracket'],
                [qr/[A-Za-z][\w-]*/, 'tag'],
            ],
            decl => $decl_rules,
            ccomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
        },
    });
}

# ======================================================================
# HTML y XML
# ======================================================================
{
    my $mk_tag = sub {
        my ($end_rules) = @_;
        return [
            [qr/\s+/, ''],
            @$end_rules,
            [qr/[A-Za-z_:\@][\w:.\@-]*(?=\s*=)/, 'attribute'],
            [qr/[A-Za-z_:\@][\w:.\@-]*/, 'attribute'],
            [qr/=/, 'operator'],
            [qr/"/, 'string', '#push:hdq'],
            [qr/'/, 'string', '#push:hsq'],
            [qr/[^\s>]/, ''],
        ];
    };
    my $tag_plain  = $mk_tag->([[qr{/?>}, 'tag', '#pop']]);
    my $text_rules = sub {
        my ($html) = @_;
        return [
            [qr/<!--/, 'comment', '#push:hcomment'],
            [qr/<!\[CDATA\[/, 'meta', '#push:hcdata'],
            [qr/<![A-Za-z][^>]*>/, 'meta'],
            [qr/<\?[\w-]*/, 'meta', '#push:hpi'],
            ($html ? ([qr/(<)(script)\b/i, ['tag', 'tag'], '#push:tag_script'],
                      [qr/(<)(style)\b/i,  ['tag', 'tag'], '#push:tag_style']) : ()),
            [qr/(<\/?)([A-Za-z][\w:.-]*)/, ['tag', 'tag'], '#push:tag'],
            [qr/&(?:#\d+|#[xX][\da-fA-F]+|[A-Za-z]\w*);/, 'escape'],
            [$URLR, 'url'],
            [qr/(?:(?!https?:\/\/)[^<&])+/, ''],
        ];
    };
    my %common = (
        hcomment => { kind => 'string', term => qr/-->/, escape => 0, class => 'comment', split => 'comment' },
        hcdata   => { kind => 'string', term => qr/\]\]>/, escape => 0, class => 'string', split => 'plain' },
        hpi      => { kind => 'string', term => qr/\?>/, escape => 0, class => 'meta', split => 'plain' },
        hdq      => { kind => 'string', term => qr/"/, escape => 0, class => 'string', split => 'str' },
        hsq      => { kind => 'string', term => qr/'/, escape => 0, class => 'string', split => 'str' },
        tag      => $tag_plain,
    );
    register({ name => 'xml', title => 'XML', exts => [qw(xml svg xsl xslt xsd rss atom plist glade ui kml gpx)],
        comment => ['<!--', ' -->'], pairs => q{()[]{}"'}, states => { root => $text_rules->(0), %common } });

    my $html = register({ name => 'html', title => 'HTML', exts => [qw(html htm xhtml shtml vue)], comment => ['<!--', ' -->'],
        pairs => q{()[]{}"'}, states => { root => $text_rules->(1), %common,
            tag_script => $mk_tag->([[qr{/>}, 'tag', '#pop'], [qr/>/, 'tag', '#set:js_in']]),
            tag_style  => $mk_tag->([[qr{/>}, 'tag', '#pop'], [qr/>/, 'tag', '#set:css_in']]),
        } });
    $html->{track} = 1;
    import_states($html, 'javascript', 'js_');
    import_states($html, 'css', 'css_');
    $html->{states}{js_in}  = [[qr{</script\s*>}i, 'tag', '#popreset'], @{ $html->{states}{js_root} }];
    $html->{states}{css_in} = [[qr{</style\s*>}i, 'tag', '#popreset'], @{ $html->{states}{css_root} }];
}

# ======================================================================
# MARKDOWN
# ======================================================================
my $md = register({
    name => 'markdown', title => 'Markdown', exts => [qw(md markdown mkd mdown)], comment => ['<!--', ' -->'], pairs => q{()[]{}`},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/#{1,6}(?=\s).*/, 'heading', undef, sub { $_[0]{pos} == 0 }],
            [qr/(?:`{3,}|~{3,}).*/, 'code', '#pushnext:fence', sub { at_line_start($_[0]) }],
            [qr/(?:-{3,}|\*{3,}|_{3,})\s*$/, 'operator', undef, sub { at_line_start($_[0]) }],
            [qr/(?:>\s?)+/, 'quote', undef, sub { at_line_start($_[0]) }],
            [qr/(?:[-*+]|\d+[.)])(?=\s)/, 'operator', undef, sub { at_line_start($_[0]) }],
            [qr/\[[ xX]\](?=\s|$)/, 'boolean'],
            [qr/<!--/, 'comment', '#push:mdcomment'],
            [qr/(``+)(?:(?!\1).)+\1|`[^`\n]+`/, 'code'],
            [qr/\\[\\`*_{}\[\]()#+.!|>-]/, 'escape'],
            [qr/(!?\[)([^\]\n]*)(\])(\()([^)\n]*)(\))/, ['operator', 'link', 'operator', 'operator', 'url', 'operator']],
            [qr/\[[^\]\n]+\]\[[^\]\n]*\]|\[[^\]\n]+\]:\s/, 'link'],
            [qr/\*\*(?=\S)(?:(?!\*\*).)+?(?<=\S)\*\*|__(?=\S)(?:(?!__).)+?(?<=\S)__/, 'bold'],
            [qr/(?<![\w*])\*(?![\s*])[^*\n]+?(?<!\s)\*(?![\w*])|(?<![\w_])_(?![\s_])[^_\n]+?(?<!\s)_(?![\w_])/, 'italic'],
            [qr/<https?:\/\/[^>\s]+>|<\/?[A-Za-z][^>\n]*>/, 'tag'],
            [$URLR, 'url'],
            [qr/\|/, 'separator'],
            [qr/(?:(?!https?:\/\/)[^`*_\[<\\|!\s])+/, ''],
        ],
        mdcomment => { kind => 'string', term => qr/-->/, escape => 0, class => 'comment', split => 'comment' },
        fence => { kind => 'lines', class => 'code', ends => sub { $_[1] =~ /^\s*(?:`{3,}|~{3,})\s*$/ ? 1 : 0 } },
    },
});

# Bloques de codigo con lenguaje (```perl, ```python ...): se colorean con el perfil del lenguaje.
{
    $md->{track} = 1;
    my @langs = (
        [perl => 'perl|pl'], [python => 'python|py'], [javascript => 'javascript|js|node'], [typescript => 'typescript|ts'],
        [bash => 'bash|sh|shell|zsh|console'], [json => 'json|jsonc'], [yaml => 'yaml|yml'], [css => 'css'], [ini => 'ini|conf'],
        [toml => 'toml'], [sql => 'sql'], [c => 'c|h'], [cpp => 'cpp|c\+\+|cc'], [java => 'java'], [go => 'go|golang'],
        [rust => 'rust|rs'], [diff => 'diff|patch'], [makefile => 'makefile|make'], [dockerfile => 'dockerfile|docker'],
    );
    my @open;
    for my $l (@langs) {
        my ($lang, $alts) = @$l;
        next unless Syn::Lang::get($lang);
        import_states($md, $lang, "x_${lang}_");
        $md->{states}{"f_$lang"} = [
            [qr/\s*(?:`{3,}|~{3,})\s*$/, 'code', '#popreset', sub { $_[0]{pos} == 0 }],
            @{ $md->{states}{"x_${lang}_root"} },
        ];
        push @open, [qr/(?:`{3,}|~{3,})[ \t]*(?i:$alts)\b.*/, 'code', "#pushnext:f_$lang", sub { at_line_start($_[0]) }];
    }
    splice(@{ $md->{states}{root} }, 2, 0, @open);
}

# ======================================================================
# Texto corriente (solo URLs) y generico (lo desconocido)
# ======================================================================
register({
    name => 'plain', title => 'Texto', exts => [qw(txt log text rst csv tsv nfo)], names => [qw(readme license copying authors changelog notas)],
    comment => ['#', ''], pairs => q{()[]{}},
    states => { root => [[$URLR, 'url'], [qr/(?:(?!https?:\/\/).)+/s, '']] },
});

register({
    name => 'generic', title => 'Generico', exts => [], comment => ['#', ''], pairs => q{()[]{}"'},
    states => {
        root => [
            [qr/\s+/, ''],
            [qr/(?<![^\s;|&(])#/, rest_comment('comment')],
            [qr{//}, rest_comment('comment')],
            [qr{/\*}, 'comment', '#push:bcomment'],
            [qr/"/, quoted_scanner('string', 'str')],
            [qr/'/, quoted_scanner('string', 'sq')],
            [$URLR, 'url'],
            [$PATHR, 'path'],
            [$BOOL, 'boolean'],
            [qr/\b(?:null|nil|none|NULL|None)\b/, 'constant'],
            [$NUMR, 'number'],
            [qr/[A-Za-z_][\w.-]*(?=\s*\()/, 'function'],
            [qr/[=!<>+\-*\/%&|^~?]+/, 'operator'],
            [qr/[;,:.]/, 'separator'],
            [qr/[()\[\]{}]/, '#bracket'],
            [qr/[A-Za-z_][\w.-]*/, ''],
        ],
        bcomment => { kind => 'string', term => qr{\*/}, escape => 0, class => 'comment', split => 'comment' },
    },
});

}  # Syn::Lang

# ----------------------------------------------------------------------
# Syn::Doc: cache incremental por documento.
#   Por cada linea guarda: texto, estado de entrada y tramos. Al editar solo
#   se recalcula desde la primera linea cambiada, y se detiene en cuanto el
#   estado de salida coincide con el que ya estaba guardado. Ademas hay una
#   cache global (estado + texto -> tramos) que absorbe inserciones y borrados.
# ----------------------------------------------------------------------
{
package Syn::Doc;

our %DOCS;
my %LCACHE; my $LCOUNT = 0;
our $MAX_LCACHE = 40000;

sub reset_all { %DOCS = (); %LCACHE = (); $LCOUNT = 0; }

sub for_file {
    my ($key, $prof) = @_;
    my $d = $DOCS{$key};
    if (!$d || $d->{prof} != $prof || $d->{mode} ne $Syn::Lexer::BR_MODE) {
        %DOCS = () if keys %DOCS > 24;
        $d = $DOCS{$key} = { prof => $prof, mode => $Syn::Lexer::BR_MODE, texts => [], starts => [$Syn::Lexer::INIT],
                             runs => [], valid => 0, w => {} };
    }
    return $d;
}

sub _lex {
    my ($d, $text, $start) = @_;
    my $prof = $d->{prof};
    if (length($text) > $Syn::OPT{max_line}) { return ([ '', length $text ], $start) }
    my $k = "$prof->{name}\x1f$d->{mode}\x1f$start\x1f$text";
    my $hit = $LCACHE{$k};
    return @$hit if $hit;
    my ($runs, $end) = Syn::Lexer::lex_line($prof, $text, $start);
    if (++$LCOUNT > $MAX_LCACHE) { %LCACHE = (); $LCOUNT = 1 }
    $LCACHE{$k} = [$runs, $end];
    return ($runs, $end);
}

# Garantiza tramos validos para las lineas $r0..$r1.
sub ensure {
    my ($d, $lines, $r0, $r1) = @_;
    my $n = @$lines;
    $r1 = $n - 1 if $r1 >= $n;
    return if $r1 < 0;
    $r0 = 0 if $r0 < 0;
    my ($texts, $starts, $runs) = ($d->{texts}, $d->{starts}, $d->{runs});
    my $valid = $d->{valid}; $valid = $n if $valid > $n;

    # Salto lejano: no se analiza todo el archivo, solo una ventana (estado inicial aproximado).
    if ($r0 - $valid > $Syn::OPT{scan_budget}) {
        my $w = $d->{w}; %$w = () if keys %$w > 3000;
        my $from = $r0 - 80; $from = 0 if $from < 0;
        my $st = $Syn::Lexer::INIT;
        for my $i ($from .. $r1) {
            my $c = $w->{$i};
            if (!$c || $c->[0] ne $lines->[$i] || $c->[2] ne $st) {
                my ($r, $e) = _lex($d, $lines->[$i], $st);
                $c = $w->{$i} = [$lines->[$i], $r, $st, $e];
            }
            $st = $c->[3];
        }
        $d->{valid} = $valid;
        return;
    }

    for my $i (0 .. $r1) {
        next if $i < $valid && defined $texts->[$i] && $texts->[$i] eq $lines->[$i];
        my $st = $starts->[$i];
        $st = $Syn::Lexer::INIT unless defined $st;
        my ($r, $e) = _lex($d, $lines->[$i], $st);
        $texts->[$i] = $lines->[$i];
        $runs->[$i]  = $r;
        my $old = $starts->[$i + 1];
        $starts->[$i + 1] = $e;
        if ($i >= $valid) { $valid = $i + 1 }
        elsif (!defined $old || $old ne $e) { $valid = $i + 1 }
    }
    $d->{valid} = $valid;
}

sub runs_for {
    my ($d, $lines, $i) = @_;
    return undef if $i < 0 || $i >= @$lines;
    if ($i < $d->{valid} && defined $d->{texts}[$i] && $d->{texts}[$i] eq $lines->[$i]) { return $d->{runs}[$i] }
    my $c = $d->{w}{$i};
    return $c->[1] if $c && $c->[0] eq $lines->[$i];
    return undef;
}

}  # Syn::Doc

# ----------------------------------------------------------------------
# Syn::Render: dibujo con Curses y volcado ANSI.
# ----------------------------------------------------------------------
{
package Syn::Render;

my %PAIR; my $next_pair = 40; my $max_pair = 255; my $has_color = 0; my %ATTR;
my ($A_BOLD, $A_DIM, $A_UL, $A_REV, $A_ITALIC) = (0, 0, 0, 0, 0);

sub _const { my $n = shift; my $v = eval { no strict 'refs'; &{"Curses::$n"}() }; return (defined $v && $v =~ /^-?\d+$/) ? $v : 0 }

# Detecta capacidades de la terminal (llamar tras start_color/use_default_colors).
sub init_curses {
    $has_color = eval { Curses::has_colors() } ? 1 : 0;
    my $ncol = eval { no strict 'refs'; &{"Curses::COLORS"}() };
    $ncol = $Curses::COLORS unless defined $ncol && $ncol =~ /^\d+$/ && $ncol > 0;
    $ncol = ($ENV{TERM} // '') =~ /256/ ? 256 : 8 unless defined $ncol && $ncol =~ /^\d+$/ && $ncol > 0;
    my $np = eval { no strict 'refs'; &{"Curses::COLOR_PAIRS"}() };
    $np = $Curses::COLOR_PAIRS unless defined $np && $np =~ /^\d+$/ && $np > 0;
    $max_pair = (defined $np && $np =~ /^\d+$/ && $np > 40) ? ($np > 4000 ? 4000 : $np - 1) : 63;
    my $want = $Syn::OPT{colors};
    my $depth = !$has_color ? 0 : $ncol >= 256 ? 256 : $ncol >= 16 ? 16 : $ncol >= 8 ? 8 : 0;
    $depth = $want if defined $want && $want =~ /^(?:16|256)$/ && $depth >= $want;
    ($A_BOLD, $A_DIM, $A_UL, $A_REV) = map { _const($_) } qw(A_BOLD A_DIM A_UNDERLINE A_REVERSE);
    $A_ITALIC = _const('A_ITALIC');
    %PAIR = (); %ATTR = (); $next_pair = 40;
    Syn::Theme::set_depth($depth);
    return $depth;
}
sub reset_attrs { %ATTR = (); }

sub _pair_for {
    my ($fg, $bg) = @_;
    my $k = "$fg,$bg";
    return $PAIR{$k} if exists $PAIR{$k};
    return 0 if $next_pair > $max_pair;
    my $p = $next_pair++;
    eval { Curses::init_pair($p, $fg, $bg); 1 } or return 0;
    return $PAIR{$k} = $p;
}

# Atributos Curses de una clase; $cl=1 aplica el fondo de la linea actual.
sub attr_of {
    my ($class, $cl) = @_;
    if (!$Syn::OPT{errors}) {            # error_highlight = no: los errores se ven como texto normal
        $class = 'string' if $class eq 'unterminated';
        $class = '' if $class eq 'error' || $class eq 'bracket_error';
    }
    my $k = ($cl ? 'C:' : '') . $class;
    return $ATTR{$k} if exists $ATTR{$k};
    my $s = Syn::Theme::style($class);
    my ($fg, $bg) = ($s->{fg}, $s->{bg});
    if ($cl) { my $c = Syn::Theme::style('cursorline'); $bg = $c->{bg} if $bg < 0 && $c->{bg} >= 0; }
    my $a = 0;
    if ($fg >= 0 || $bg >= 0) {
        my $p = _pair_for($fg, $bg);
        $a |= eval { Curses::COLOR_PAIR($p) } // 0 if $p;
    }
    $a |= $A_BOLD if $s->{bold}; $a |= $A_DIM if $s->{dim}; $a |= $A_UL if $s->{ul};
    $a |= $A_REV if $s->{rev}; $a |= $A_ITALIC if $s->{italic};
    return $ATTR{$k} = $a;
}

# Par de color con el fondo de la linea actual (para las guias de sangria).
sub cursorline_pair {
    my ($fg) = @_;
    my $c = Syn::Theme::style('cursorline');
    return 0 if $c->{bg} < 0;
    return _pair_for($fg, $c->{bg});
}

# Dibuja una linea con tramos. $o: y x text runs offset avail tabw put cl marks width
sub draw_line {
    my ($o) = @_;
    my ($text, $runs, $off, $avail, $tabw, $put) = @{$o}{qw(text runs offset avail tabw put)};
    my ($y, $x0, $cl, $marks) = @{$o}{qw(y x cl marks)};
    my ($sel, $word, $wskip, $trail, $iscur) = @{$o}{qw(sel word wskip trail cur)};
    $tabw ||= 4;
    my %wm;                                   # ocurrencias de la palabra bajo el cursor
    if (defined $word && length $word) {
        while ($text =~ /(?<![\w\$\@%])\Q$word\E(?!\w)/g) {
            next if $wskip && $-[0] <= $wskip->[0] && $wskip->[0] <= $+[0];
            $wm{$_} = 1 for $-[0] .. $+[0] - 1;
        }
    }
    my $tstart = ($trail && !$iscur && $text =~ /[ \t]+$/) ? $-[0] : -1;   # espacios finales
    my @ru = $runs ? @$runs : ('', length $text);
    my ($ri, $rrem) = (0, $ru[1]);
    my $pos = 0; my $end = $off + $avail;
    my ($buf, $bcol, $battr) = ('', 0, undef);
    my $flush = sub {
        return unless length $buf;
        Curses::attrset($battr) if $battr;
        $put->($y, $x0 + $bcol, $buf);
        Curses::attrset(0) if $battr;
        $buf = '';
    };
    my $ci = 0; my $last_col = 0;
    for my $c (split //, $text) {
        while ($rrem <= 0 && $ri * 2 + 2 < @ru) { $ri++; $rrem = $ru[$ri * 2 + 1] }
        my $cls = $ru[$ri * 2] // '';
        $rrem--;
        my ($cw, $out);
        if    ($c eq "\t") { $cw = $tabw - ($pos % $tabw); $out = ' ' x $cw }
        elsif ($c ge ' ' && $c lt "\x7f") { $cw = 1; $out = $c }
        else { $cw = main::char_visual_width($c); $out = $c }
        my $vis = $cw ? ($pos >= $off && $pos + $cw <= $end) : ($pos >= $off && $pos < $end);
        if ($vis) {
            my $a;
            if    ($marks && $marks->{$ci})                         { $a = attr_of('match', 0) }
            elsif ($sel && $pos >= $sel->[0] && $pos < $sel->[1])   { $a = attr_of($cls, 0) | $A_REV }
            elsif ($tstart >= 0 && $ci >= $tstart)                  { $a = attr_of('trailing', 0) }
            else { $a = attr_of($cls, $cl); $a |= $A_UL if $wm{$ci}; }
            if (!defined $battr || $a != $battr) { $flush->(); $battr = $a; $bcol = $pos - $off; }
            $buf .= $out;
            $last_col = $pos - $off + $cw;
        }
        $pos += $cw; $ci++;
        last if $pos >= $end && $cw;
    }
    $flush->();
    if ($cl && $last_col < $avail) {
        my $a = attr_of('', 1);
        Curses::attrset($a) if $a;
        $put->($y, $x0 + $last_col, ' ' x ($avail - $last_col));
        Curses::attrset(0) if $a;
    }
}

# ---- ANSI puro (para --highlight) ----
sub ansi_sgr {
    my ($class) = @_;
    my $s = Syn::Theme::style($class);
    my @c;
    push @c, 1 if $s->{bold}; push @c, 2 if $s->{dim}; push @c, 3 if $s->{italic}; push @c, 4 if $s->{ul}; push @c, 7 if $s->{rev};
    my $d = $Syn::Theme::depth;
    for my $p (['fg', 30, 90, 38], ['bg', 40, 100, 48]) {
        my ($k, $b, $br, $ext) = @$p; my $v = $s->{$k};
        next if $v < 0;
        if ($d >= 256 && $v >= 16) { push @c, "$ext;5;$v" }
        elsif ($v < 8) { push @c, $b + $v }
        elsif ($v < 16) { push @c, $br + $v - 8 }
        else { push @c, "$ext;5;$v" }
    }
    return @c ? "\e[" . join(';', @c) . 'm' : '';
}

sub ansi_line {
    my ($text, $runs, $tabw) = @_;
    $tabw ||= 8;
    my @ru = $runs ? @$runs : ('', length $text);
    my $out = ''; my $pos = 0; my $p = 0;
    for (my $i = 0; $i < @ru; $i += 2) {
        my $seg = substr($text, $p, $ru[$i + 1]); $p += $ru[$i + 1];
        $seg =~ s/\t/' ' x ($tabw - (($pos++) % $tabw))/ge if 0;
        my $sgr = ansi_sgr($ru[$i]);
        $out .= $sgr ? "$sgr$seg\e[0m" : $seg;
    }
    return $out;
}

}  # Syn::Render

# ----------------------------------------------------------------------
# Syn: fachada. Opciones, documento actual, parejas, auto-cierre, contexto.
# ----------------------------------------------------------------------
{
package Syn;

our %OPT = (enabled => 1, cursorline => 1, autopair => 1, matchbr => 1, errors => 1, wordhl => 1, trailing => 0, max_line => 6000,
            scan_budget => 6000, colors => 'auto', match_limit => 2500);
our %OVERRIDE;                  # nombre de archivo => lenguaje elegido a mano
our $CUR;                       # documento del cuadro actual (o undef)
our $CUR_LINES;
our $CUR_PROF;

sub enabled { return $OPT{enabled} ? 1 : 0 }

sub _bool { my ($v) = @_; return $v =~ /^(?:1|yes|si|sí|on|true|activado)$/i ? 1 : 0 }

# Lee opciones del archivo de configuracion. Devuelve 1 si la clave es de este modulo.
sub config {
    my ($k, $v) = @_;
    $k = lc $k;
    if    ($k eq 'syntax')            { $OPT{enabled}    = _bool($v); return 1 }
    elsif ($k eq 'syntax_theme')      { Syn::Theme::set_theme($v); return 1 }
    elsif ($k eq 'syntax_colors')     { $OPT{colors} = $v =~ /^(16|256)$/ ? $1 : 'auto'; return 1 }
    elsif ($k eq 'cursor_line')       { $OPT{cursorline} = _bool($v); return 1 }
    elsif ($k eq 'auto_pair')         { $OPT{autopair}   = _bool($v); return 1 }
    elsif ($k eq 'match_brackets')    { $OPT{matchbr}    = _bool($v); return 1 }
    elsif ($k eq 'error_highlight')   { $OPT{errors}     = _bool($v); return 1 }
    elsif ($k eq 'export_theme')      { $OPT{export_theme} = $v =~ /^(?:oscuro|dark|default)$/i ? 'default' : $v =~ /^mono$/i ? 'mono' : 'light'; return 1 }
    elsif ($k eq 'language')          { $I18n::CONFIG_LANG = $v; return 1 }
    elsif ($k eq 'lang_dir')          { I18n::load_dir($v); return 1 }
    elsif ($k eq 'word_highlight')    { $OPT{wordhl}     = _bool($v); return 1 }
    elsif ($k eq 'trailing_ws')       { $OPT{trailing}   = _bool($v); return 1 }
    elsif ($k eq 'syntax_max_line')   { $OPT{max_line}   = $v + 0 if $v =~ /^\d+$/ && $v > 100; return 1 }
    elsif ($k eq 'syntax_scan_budget'){ $OPT{scan_budget}= $v + 0 if $v =~ /^\d+$/ && $v > 100; return 1 }
    elsif ($k eq 'bracket_colors')    { $Syn::Lexer::BR_MODE = $v =~ /^type/i ? 'type' : 'depth'; return 1 }
    elsif ($k eq 'syntax_assoc') {                       # lenguaje: .ext, nombre, ...
        if ($v =~ /^\s*([\w+-]+)\s*:\s*(.+)$/) { Syn::Lang::associate($1, map { s/^\s+|\s+$//gr } split /,/, $2) }
        return 1;
    }
    elsif ($k eq 'syntax_dir')        { load_dir($v); return 1 }
    elsif ($k =~ /^syntax_color\.(\w+)$/) { Syn::Theme::override($1, $v); return 1 }
    return 0;
}

# Perfiles extra: cada archivo *.pl del directorio devuelve un hashref de perfil.
sub load_dir {
    my ($dir) = @_;
    $dir =~ s/^~/$ENV{HOME}/ if defined $ENV{HOME};
    return unless -d $dir;
    for my $f (sort glob("$dir/*.pl")) {
        my $p = do $f;
        if (ref $p eq 'HASH' && $p->{name}) { Syn::Lang::register($p) }
        elsif ($@) { warn "Perfil de sintaxis $f: $@" }
    }
}

sub reset_caches { Syn::Doc::reset_all(); Syn::Render::reset_attrs(); }

sub set_bracket_mode { my ($m) = @_; $Syn::Lexer::BR_MODE = $m eq 'type' ? 'type' : 'depth'; reset_caches(); }

sub profile_for {
    my ($filename, $first) = @_;
    my $name = $OVERRIDE{ $filename // '' };
    return Syn::Lang::get($name) if $name && Syn::Lang::get($name);
    return Syn::Lang::detect($filename, $first);
}

# Prepara el cuadro: devuelve el documento con tramos validos para las filas r0..r1.
sub begin_frame {
    my ($lines, $filename, $r0, $r1) = @_;
    ($CUR, $CUR_LINES, $CUR_PROF) = (undef, $lines, undef);
    return undef unless $OPT{enabled};
    my $prof = profile_for($filename, $lines->[0]);
    return undef unless $prof;
    $Syn::Lexer::BR_MODE = $Syn::Lexer::BR_MODE;     # (la clave de cache ya incluye el modo)
    my $d = Syn::Doc::for_file($filename // '', $prof);
    Syn::Doc::ensure($d, $lines, $r0, $r1);
    $CUR_PROF = $prof;
    return $CUR = $d;
}

sub runs { my ($row) = @_; return $CUR ? Syn::Doc::runs_for($CUR, $CUR_LINES, $row) : undef }

sub _is_bracket_class { return $_[0] =~ /^b[dpsc]\d$/ ? 1 : 0 }

# Clase del caracter en la posicion $x de la fila $y.
sub class_at {
    my ($y, $x) = @_;
    my $r = runs($y) or return '';
    my $p = 0;
    for (my $i = 0; $i < @$r; $i += 2) { $p += $r->[$i + 1]; return $r->[$i] if $x < $p }
    return '';
}

# Busca el delimitador que corresponde al que esta bajo el cursor (o justo antes).
# Devuelve (y, x, py, px) o lista vacia.
sub find_match {
    my ($y, $x) = @_;
    return () unless $CUR && $CUR_LINES;
    my $lines = $CUR_LINES;
    my $line = $lines->[$y]; return () unless defined $line;
    my ($bx, $ch);
    for my $p ($x, $x - 1) {
        next if $p < 0 || $p >= length $line;
        my $c = substr($line, $p, 1);
        next unless $c =~ /[()\[\]{}]/;
        next unless _is_bracket_class(class_at($y, $p));
        ($bx, $ch) = ($p, $c); last;
    }
    return () unless defined $bx;
    my %pair = ('(' => ')', '[' => ']', '{' => '}', ')' => '(', ']' => '[', '}' => '{');
    my $other = $pair{$ch}; my $fwd = $ch =~ /[(\[{]/;
    my $depth = 0; my $limit = $OPT{match_limit};
    my $i = $y;
    while ($i >= 0 && $i < @$lines && abs($i - $y) <= $limit) {
        Syn::Doc::ensure($CUR, $lines, 0, $i) if $fwd && $i > $CUR->{valid} - 1;
        my $r = Syn::Doc::runs_for($CUR, $lines, $i);
        if ($r) {
            my $text = $lines->[$i];
            my @cand;                                         # posiciones de delimitadores reales
            my $p = 0;
            for (my $k = 0; $k < @$r; $k += 2) {
                my $n = $r->[$k + 1];
                if (_is_bracket_class($r->[$k])) { push @cand, $p .. $p + $n - 1 }
                $p += $n;
            }
            @cand = reverse @cand unless $fwd;
            for my $q (@cand) {
                next if $i == $y && ($fwd ? $q <= $bx : $q >= $bx);
                my $c = substr($text, $q, 1);
                if    ($c eq $ch)    { $depth++ }
                elsif ($c eq $other) { if ($depth == 0) { return ($y, $bx, $i, $q) } $depth-- }
            }
        }
        $i += $fwd ? 1 : -1;
    }
    return ();
}

# Marcas { fila => { columna => 1 } } para resaltar la pareja bajo el cursor.
sub match_marks {
    my ($y, $x) = @_;
    return () unless $OPT{matchbr};
    my ($a, $ax, $b, $bx) = find_match($y, $x);
    return () unless defined $b;
    my %m; $m{$a}{$ax} = 1; $m{$b}{$bx} = 1;
    return %m;
}

# Palabra (identificador) bajo el cursor, para resaltar sus otras apariciones.
sub word_at {
    my ($y, $x) = @_;
    my $l = $CUR_LINES ? ($CUR_LINES->[$y] // '') : '';
    return '' if length($l) > 2000;
    while ($l =~ /(\$?\w+)/g) {
        next if $+[0] < $x;
        last if $-[0] > $x;
        my $w = $1;
        return (length($w) >= 2 && $w !~ /^\$?\d+$/) ? $w : '';
    }
    return '';
}

# Caracteres que se cierran solos en el lenguaje actual.
sub pair_chars { return $CUR_PROF ? ($CUR_PROF->{pairs} // '') : q{()[]{}"'} }

# ?El cursor esta en un comentario? (no se autocierra nada en ellos)
sub in_comment {
    my ($y, $x) = @_;
    return 0 unless $CUR && $x > 0;
    return class_at($y, $x - 1) =~ /^(?:comment|todo|pod)$/ ? 1 : 0;
}

}  # Syn


# ----------------------------------------------------------------------
# Syn::Export: exporta el documento (con los colores del resaltado) a otros
# formatos. Todo en Perl puro: el PDF se escribe a mano (fuentes Courier
# estandar, sin incrustar nada ni usar programas externos).
#   render($formato, \%o) -> ($datos, $es_binario)
#   %o: lines runs title lang theme numbers tabw
# ----------------------------------------------------------------------
{
package Syn::Export;

use Encode ();

our @FORMATS = qw(txt html md rtf ansi json pdf);
our %EXT = (txt => 'txt', html => 'html', md => 'md', rtf => 'rtf', ansi => 'ans', json => 'json', pdf => 'pdf');
our %FENCE = (perl => 'perl', bash => 'bash', python => 'python', javascript => 'javascript', typescript => 'typescript',
              json => 'json', yaml => 'yaml', toml => 'toml', ini => 'ini', html => 'html', xml => 'xml', css => 'css',
              c => 'c', cpp => 'cpp', java => 'java', go => 'go', rust => 'rust', sql => 'sql', diff => 'diff',
              makefile => 'makefile', dockerfile => 'dockerfile');

sub formats { return @FORMATS }
sub ext     { return $EXT{ $_[0] } }

# Expande tabuladores y devuelve (\@caracteres, \@clases) alineados.
sub _expand {
    my ($text, $runs, $tabw) = @_;
    my (@ch, @cl); my $col = 0; my $ci = 0;
    my @ru = $runs ? @$runs : ('', length $text);
    for (my $i = 0; $i < @ru; $i += 2) {
        my $cls = $ru[$i];
        for my $c (split //, substr($text, $ci, $ru[$i + 1])) {
            if ($c eq "\t") { my $n = $tabw - ($col % $tabw); push @ch, (' ') x $n; push @cl, ($cls) x $n; $col += $n }
            else            { push @ch, $c; push @cl, $cls; $col++ }
        }
        $ci += $ru[$i + 1];
    }
    return (\@ch, \@cl);
}

# Tramos [clase, texto] de un rango de caracteres.
sub _segments {
    my ($ch, $cl, $from, $to) = @_;
    my @seg;
    for my $k ($from .. $to - 1) {
        if (@seg && $seg[-1][0] eq $cl->[$k]) { $seg[-1][1] .= $ch->[$k] } else { push @seg, [$cl->[$k], $ch->[$k]] }
    }
    return @seg;
}

sub _hex { return sprintf('#%02x%02x%02x', @{ $_[0] }) }

sub _esc_html { my ($s) = @_; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; $s =~ s/"/&quot;/g; return $s }

sub _prepared {
    my ($o) = @_;
    my @rows;
    for my $i (0 .. $#{ $o->{lines} }) { push @rows, [_expand($o->{lines}[$i], $o->{runs}[$i], $o->{tabw})] }
    return @rows;
}

# ---- TXT ------------------------------------------------------------
sub txt {
    my ($o) = @_;
    my $w = length scalar @{ $o->{lines} };
    my @out;
    for my $i (0 .. $#{ $o->{lines} }) {
        push @out, ($o->{numbers} ? sprintf("%*d  ", $w, $i + 1) : '') . $o->{lines}[$i];
    }
    return join("\n", @out) . "\n";
}

# ---- HTML -----------------------------------------------------------
sub html {
    my ($o) = @_;
    my $page = Syn::Theme::export_page($o->{theme});
    my $w = length scalar @{ $o->{lines} };
    my (%used, @body);
    my @rows = _prepared($o);
    for my $i (0 .. $#rows) {
        my ($ch, $cl) = @{ $rows[$i] };
        my $line = $o->{numbers} ? sprintf('<span class="ln">%*d  </span>', $w, $i + 1) : '';
        for my $s (_segments($ch, $cl, 0, scalar @$ch)) {
            my ($c, $t) = @$s;
            if ($c eq '') { $line .= _esc_html($t) }
            else          { $used{$c} = 1; $line .= '<span class="s-' . $c . '">' . _esc_html($t) . '</span>' }
        }
        push @body, $line;
    }
    my $css = '';
    for my $c (sort keys %used) {
        my $st = Syn::Theme::export_style($c, $o->{theme});
        my @r;
        push @r, 'color:' . _hex($st->{fg}) if $st->{fg};
        push @r, 'background:' . _hex($st->{bg}) if $st->{bg};
        push @r, 'font-weight:bold' if $st->{bold};
        push @r, 'font-style:italic' if $st->{italic};
        push @r, 'text-decoration:underline' if $st->{ul};
        $css .= ".s-${c}{" . join(';', @r) . "}\n" if @r;
    }
    my $title = _esc_html($o->{title});
    return "<!DOCTYPE html>\n<html lang=\"es\">\n<head>\n<meta charset=\"utf-8\">\n<title>$title</title>\n<style>\n"
        . "body{margin:0;background:" . _hex($page->{bg}) . "}\n"
        . "pre{margin:0;padding:1em;color:" . _hex($page->{fg}) . ";font:13px/1.45 \"DejaVu Sans Mono\",Consolas,monospace;tab-size:4;overflow-x:auto}\n"
        . ".ln{color:" . _hex($page->{gutter}) . ";user-select:none}\n$css</style>\n</head>\n<body>\n<pre>"
        . join("\n", @body) . "</pre>\n</body>\n</html>\n";
}

# ---- Markdown -------------------------------------------------------
sub md {
    my ($o) = @_;
    return join("\n", @{ $o->{lines} }) . "\n" if $o->{lang} eq 'markdown';
    my $max = 2;
    for my $l (@{ $o->{lines} }) { while ($l =~ /(`+)/g) { $max = length($1) if length($1) > $max } }
    my $fence = '`' x ($max + 1);
    my $tag = $FENCE{ $o->{lang} } // '';
    my $w = length scalar @{ $o->{lines} };
    my @body = $o->{numbers} ? map { sprintf("%*d  %s", $w, $_ + 1, $o->{lines}[$_]) } 0 .. $#{ $o->{lines} } : @{ $o->{lines} };
    return "# $o->{title}\n\n$fence$tag\n" . join("\n", @body) . "\n$fence\n";
}

# ---- ANSI -----------------------------------------------------------
sub ansi {
    my ($o) = @_;
    my $w = length scalar @{ $o->{lines} };
    my @rows = _prepared($o); my @out;
    for my $i (0 .. $#rows) {
        my ($ch, $cl) = @{ $rows[$i] };
        my $line = $o->{numbers} ? sprintf("\e[2m%*d\e[0m  ", $w, $i + 1) : '';
        for my $s (_segments($ch, $cl, 0, scalar @$ch)) {
            my $sgr = $s->[0] eq '' ? '' : Syn::Render::ansi_sgr($s->[0]);
            $line .= $sgr ? "$sgr$s->[1]\e[0m" : $s->[1];
        }
        push @out, $line;
    }
    return join("\n", @out) . "\n";
}

# ---- JSON -----------------------------------------------------------
sub json {
    my ($o) = @_;
    require JSON::PP;
    return JSON::PP->new->pretty->canonical->utf8(0)->encode({
        file => $o->{title}, language => $o->{lang}, line_count => scalar @{ $o->{lines} }, lines => $o->{lines},
    });
}

# ---- RTF ------------------------------------------------------------
sub _rtf_text {
    my ($s) = @_;
    my $o = '';
    for my $c (split //, $s) {
        my $n = ord $c;
        if    ($c eq '\\' || $c eq '{' || $c eq '}') { $o .= "\\$c" }
        elsif ($n < 128 && $n >= 32)                 { $o .= $c }
        elsif ($n >= 128) {
            my @u = $n > 0xFFFF ? (0xD800 + (($n - 0x10000) >> 10), 0xDC00 + (($n - 0x10000) & 0x3FF)) : ($n);
            $o .= '\\u' . ($_ > 32767 ? $_ - 65536 : $_) . '?' for @u;
        }
    }
    return $o;
}

sub rtf {
    my ($o) = @_;
    my $theme = $o->{theme} eq 'default' ? 'light' : $o->{theme};      # RTF siempre sobre papel blanco
    my (@colors, %cidx);
    my $color = sub { my $rgb = shift; my $k = join ',', @$rgb; return $cidx{$k} //= do { push @colors, $rgb; scalar @colors } };
    my $w = length scalar @{ $o->{lines} };
    my @rows = _prepared($o); my @out;
    for my $i (0 .. $#rows) {
        my ($ch, $cl) = @{ $rows[$i] };
        my $line = '';
        $line .= sprintf('{\\cf%d %s}', $color->([130, 130, 130]), sprintf("%*d  ", $w, $i + 1)) if $o->{numbers};
        for my $s (_segments($ch, $cl, 0, scalar @$ch)) {
            my ($c, $t) = @$s;
            my $st = Syn::Theme::export_style($c, $theme);
            my $f = '';
            $f .= '\\cf' . $color->($st->{fg}) if $st->{fg};
            $f .= '\\highlight' . $color->($st->{bg}) if $st->{bg};
            $f .= '\\b' if $st->{bold}; $f .= '\\i' if $st->{italic}; $f .= '\\ul' if $st->{ul};
            $line .= length $f ? '{' . $f . ' ' . _rtf_text($t) . '}' : _rtf_text($t);
        }
        push @out, $line;
    }
    my $tbl = join '', map { sprintf('\\red%d\\green%d\\blue%d;', @$_) } @colors;
    return "{\\rtf1\\ansi\\ansicpg1252\\deff0{\\fonttbl{\\f0\\fmodern\\fcharset0 Courier New;}}{\\colortbl ;$tbl}\n"
        . "\\viewkind4\\uc1\\pard\\f0\\fs18\n" . join("\\line\n", @out) . "\n}\n";
}

# ---- PDF ------------------------------------------------------------
sub _pdf_str {
    my ($s) = @_;
    my $b = Encode::encode('cp1252', $s, sub { '?' });
    $b =~ s/[\x00-\x08\x0b-\x1f\x7f]/ /g;
    $b =~ s/([\\()])/\\$1/g;
    return $b;
}

sub _rg { return sprintf('%.3f %.3f %.3f', map { $_ / 255 } @{ $_[0] }) }

sub pdf {
    my ($o) = @_;
    my ($W, $H, $ml, $mr, $mt, $mb) = (595.28, 841.89, 40, 40, 52, 46);
    my ($fs, $lead) = (9, 11.2);
    my $cw = $fs * 0.6;
    my $cols = int(($W - $ml - $mr) / $cw);
    my $nl = scalar @{ $o->{lines} };
    my $gw = $o->{numbers} ? length($nl) + 2 : 0;
    my $tc = $cols - $gw; $tc = 20 if $tc < 20;
    my $rows_pp = int(($H - $mt - $mb) / $lead);
    my $theme = $o->{theme};
    my $page = Syn::Theme::export_page($theme);

    my @rows;                                         # [numero|undef, [segmentos]]
    for my $i (0 .. $nl - 1) {
        my ($ch, $cl) = _expand($o->{lines}[$i], $o->{runs}[$i], $o->{tabw});
        if (!@$ch) { push @rows, [$i + 1, []]; next }
        for (my $s = 0; $s < @$ch; $s += $tc) {
            my $e = $s + $tc; $e = scalar @$ch if $e > @$ch;
            push @rows, [$s == 0 ? $i + 1 : undef, [_segments($ch, $cl, $s, $e)]];
        }
    }
    push @rows, [undef, []] unless @rows;
    my $np = int((@rows + $rows_pp - 1) / $rows_pp);

    my $font = sub { my ($b, $i) = @_; return 'F' . (1 + ($b ? 1 : 0) + ($i ? 2 : 0)) };
    my $text = sub { my ($x, $y, $f, $rgb, $s) = @_; return sprintf("BT /%s %s Tf %s rg %.2f %.2f Td (%s) Tj ET\n", $f, $fs, _rg($rgb), $x, $y, _pdf_str($s)) };

    my @content;
    for my $p (0 .. $np - 1) {
        my $c = '';
        $c .= sprintf("%s rg 0 0 %.2f %.2f re f\n", _rg($page->{bg}), $W, $H) if $theme eq 'default';
        $c .= $text->($ml, $H - 28, 'F1', $page->{gutter}, $o->{title});
        $c .= $text->($W / 2 - 24, 24, 'F1', $page->{gutter}, sprintf('Página %d de %d', $p + 1, $np));
        my @slice = @rows[$p * $rows_pp .. ($p == $np - 1 ? $#rows : ($p + 1) * $rows_pp - 1)];
        for my $k (0 .. $#slice) {
            my ($n, $segs) = @{ $slice[$k] };
            my $y = $H - $mt - $k * $lead;
            my $x = $ml;
            $c .= $text->($x, $y, 'F1', $page->{gutter}, sprintf('%*d', $gw - 2, $n)) if $gw && defined $n;
            $x += $gw * $cw;
            for my $s (@$segs) {
                my ($cls, $t) = @$s;
                my $st = Syn::Theme::export_style($cls, $theme);
                my $wd = length($t) * $cw;
                $c .= sprintf("%s rg %.2f %.2f %.2f %.2f re f\n", _rg($st->{bg}), $x, $y - 2.4, $wd, $lead) if $st->{bg};
                $c .= $text->($x, $y, $font->($st->{bold}, $st->{italic}), $st->{fg} || $page->{fg}, $t);
                $c .= sprintf("%s RG 0.4 w %.2f %.2f m %.2f %.2f l S\n", _rg($st->{fg} || $page->{fg}), $x, $y - 1.4, $x + $wd, $y - 1.4) if $st->{ul};
                $x += $wd;
            }
        }
        push @content, $c;
    }

    my @obj;                                          # cuerpos; el indice + 1 es el numero de objeto
    my $first_page = 8;
    my $kids = join ' ', map { ($first_page + 2 * $_) . ' 0 R' } 0 .. $np - 1;
    $obj[0] = '<< /Type /Catalog /Pages 2 0 R >>';
    $obj[1] = "<< /Type /Pages /Kids [ $kids ] /Count $np >>";
    my @bf = qw(Courier Courier-Bold Courier-Oblique Courier-BoldOblique);
    $obj[2 + $_] = "<< /Type /Font /Subtype /Type1 /BaseFont /$bf[$_] /Encoding /WinAnsiEncoding >>" for 0 .. 3;
    my @t = localtime;
    $obj[6] = sprintf('<< /Title (%s) /Producer (edit.pl) /CreationDate (D:%04d%02d%02d%02d%02d%02d) >>',
                      _pdf_str($o->{title}), $t[5] + 1900, $t[4] + 1, @t[3, 2, 1, 0]);
    for my $p (0 .. $np - 1) {
        my $cn = $first_page + 2 * $p + 1;
        $obj[$first_page - 1 + 2 * $p] = sprintf('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] '
            . '/Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R >> >> /Contents %d 0 R >>', $W, $H, $cn);
        my $data = $content[$p]; utf8::downgrade($data);
        $obj[$cn - 1] = "<< /Length " . length($data) . " >>\nstream\n$data" . "endstream";
    }
    my $out = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n";
    my @off;
    for my $i (0 .. $#obj) {
        $off[$i] = length $out;
        $out .= ($i + 1) . " 0 obj\n$obj[$i]\nendobj\n";
    }
    my $xref = length $out;
    $out .= "xref\n0 " . (@obj + 1) . "\n0000000000 65535 f \n" . join('', map { sprintf("%010d 00000 n \n", $_) } @off);
    $out .= "trailer\n<< /Size " . (@obj + 1) . " /Root 1 0 R /Info 7 0 R >>\nstartxref\n$xref\n%%EOF\n";
    return $out;
}

sub render {
    my ($fmt, $o) = @_;
    $o->{tabw} ||= 4;
    $o->{theme} = 'light' unless $Syn::Theme::THEMES{ $o->{theme} // '' };
    return (pdf($o), 1) if $fmt eq 'pdf';
    return (txt($o), 0)  if $fmt eq 'txt';
    return (html($o), 0) if $fmt eq 'html';
    return (md($o), 0)   if $fmt eq 'md';
    return (rtf($o), 0)  if $fmt eq 'rtf';
    return (ansi($o), 0) if $fmt eq 'ansi';
    return (json($o), 0) if $fmt eq 'json';
    die "Formato de exportacion desconocido: $fmt\n";
}

}  # Syn::Export

# Tramos de TODAS las lineas (para exportar). Devuelve (\@tramos, nombre_del_lenguaje).
{
package Syn;
sub export_runs {
    my ($lines, $filename) = @_;
    my $prof = profile_for($filename, $lines->[0]);
    my @runs = (undef) x @$lines;
    if ($Syn::OPT{enabled} && $prof && @$lines) {
        my $key = "export\0" . ($filename // '');
        my $d = Syn::Doc::for_file($key, $prof);
        Syn::Doc::ensure($d, $lines, 0, $#$lines);
        $runs[$_] = Syn::Doc::runs_for($d, $lines, $_) for 0 .. $#$lines;
        delete $Syn::Doc::DOCS{$key};
    }
    return (\@runs, $prof ? $prof->{name} : 'plain');
}
}

# ======================================================================
# IDIOMAS (I18n): interfaz multilingue.
#
#   El editor esta escrito en espanol; cada texto visible se traduce AL MOSTRARLO
#   (barra de estado, preguntas, ayuda, panel) buscando el texto en espanol en
#   el paquete del idioma activo. Si falta la traduccion se usa el ingles y,
#   si tampoco, el espanol original.
#
#   Plantillas: en las claves los datos variables se escriben {} (o {1}, {2}
#   para cambiar el orden). Ejemplo:  Guardado en {}  ->  Saved to {}
#
#   Idiomas incluidos: es, en, pt. Se anaden mas con paquetes externos (*.lang)
#   en el directorio lang_dir o con el comando "language template" (genera uno).
#
#   Preferencia persistente: archivo "prefs" junto al archivo de configuracion
#   (solo guarda lo que se cambia desde el editor; "reset" lo borra).
# ======================================================================
{
package I18n;

our $lang    = 'es';                 # idioma activo
our $DEFAULT = 'es';                 # idioma de fabrica
our $CONFIG_LANG;                    # clave "language" del archivo de configuracion
our $PREFS_PATH;                     # archivo de preferencias persistentes
our $LANG_DIR;                       # directorio de paquetes de idioma del usuario (*.lang)
our %PACK;                           # codigo => { name, map => {es => traduccion}, tmpl => [...] }
our @ORDER;
my  %CACHE;
my  $SEP = "\x{00A6}";               # separador de columnas del formato de datos

# Alias aceptados al elegir idioma.
my %ALIAS = (
    'espanol' => 'es', 'español' => 'es', 'spanish' => 'es', 'castellano' => 'es',
    'english' => 'en', 'ingles' => 'en', 'inglés' => 'en',
    'portugues' => 'pt', 'português' => 'pt', 'portuguese' => 'pt',
);

sub _norm { my $s = lc(shift // ''); $s =~ s/^\s+|\s+$//g; return $s }

# Marcadores: {} cualquier texto, {#} solo digitos, {N} (solo en la traduccion) reordena.
sub _template_regex {
    my ($key) = @_;
    return undef unless $key =~ /\{(?:\d+|#)?\}/;
    my @tok = split /(\{(?:\d+|#)?\})/, $key, -1;
    my ($re, $lit) = ('', 0);
    for my $t (@tok) {
        if    ($t eq '{#}')              { $re .= '(\d+(?:\.\d+)?)' }
        elsif ($t =~ /^\{(?:\d+)?\}$/)   { $re .= '(.*?)' }
        else                             { $re .= quotemeta $t; $lit += length $t }
    }
    return (qr/^$re$/s, $lit);
}

# Registra un idioma: $map = { texto_en_espanol => traduccion }.
sub add_pack {
    my ($code, $name, $map) = @_;
    $code = lc $code;
    push @ORDER, $code unless $PACK{$code};
    my $p = $PACK{$code} ||= { name => $name, map => {}, tmpl => [] };
    $p->{name} = $name if defined $name && length $name;
    for my $k (keys %$map) {
        my $v = $map->{$k};
        next unless defined $v && length $v;
        $p->{map}{$k} = $v;
    }
    $p->{tmpl} = [];                                   # se recompila al primer uso
    %CACHE = ();
}

sub _templates {
    my ($p) = @_;
    return $p->{tmpl} if @{ $p->{tmpl} };
    my @t;
    for my $k (keys %{ $p->{map} }) {
        my ($re, $weight) = _template_regex($k);
        push @t, [$re, $p->{map}{$k}, $weight] if $re;
    }
    @t = sort { $b->[2] <=> $a->[2] } @t;              # primero las mas especificas
    return $p->{tmpl} = \@t;
}

# Datos incluidos: lineas "es ¦ en ¦ pt"; la cabecera "#cols: es en pt" fija las columnas.
sub load_builtin {
    my ($text) = @_;
    my @cols; my %maps; my %names = (es => 'Español', en => 'English', pt => 'Português');
    for my $line (split /\n/, $text) {
        next if $line =~ /^\s*$/;
        if ($line =~ /^#cols:\s*(.+)$/) { @cols = split ' ', $1; next }
        next if $line =~ /^#/;
        my @f = map { s/^\s+|\s+$//gr } split /\s*\Q$SEP\E\s*/, $line, -1;
        my $es = $f[0];
        next unless defined $es && length $es;
        for my $i (1 .. $#cols) { $maps{ $cols[$i] }{$es} = $f[$i] if defined $f[$i] && length $f[$i] }
    }
    add_pack('es', $names{es}, {});
    add_pack($_, $names{$_} // uc $_, $maps{$_}) for grep { $_ ne 'es' } @cols;
}

# Paquete externo: cabecera "code: fr" y "name: Francais", despues "es ¦ traduccion".
sub load_pack_file {
    my ($path) = @_;
    open my $fh, '<:encoding(UTF-8)', $path or return 0;
    my ($code, $name, %map);
    while (my $line = <$fh>) {
        chomp $line; $line =~ s/\r$//;
        next if $line =~ /^\s*$/ || $line =~ /^\s*#/;
        if    ($line =~ /^code:\s*([A-Za-z_-]{2,10})\s*$/) { $code = lc $1; next }
        elsif ($line =~ /^name:\s*(.+?)\s*$/)             { $name = $1; next }
        my ($es, $tr) = map { s/^\s+|\s+$//gr } split /\s*\Q$SEP\E\s*/, $line, 2;
        $map{$es} = $tr if defined $es && length $es && defined $tr && length $tr && $tr ne $es;
    }
    close $fh;
    return 0 unless $code && %map;
    add_pack($code, $name // uc $code, \%map);
    return 1;
}

sub load_dir {
    my ($dir) = @_;
    return 0 unless defined $dir && length $dir;
    $dir =~ s/^~/$ENV{HOME}/ if defined $ENV{HOME};
    return 0 unless -d $dir;
    my $n = 0;
    for my $f (sort glob("$dir/*.lang")) { $n += load_pack_file($f) }
    return $n;
}

sub languages { return map { [$_, $PACK{$_}{name}] } @ORDER }
sub name_of   { my ($c) = @_; return $PACK{$c} ? $PACK{$c}{name} : $c }
sub has       { return $PACK{ lc($_[0] // '') } ? 1 : 0 }

# Idioma del sistema (LC_ALL, LC_MESSAGES, LANG); si no hay paquete: ingles.
sub auto_language {
    for my $v ($ENV{LC_ALL}, $ENV{LC_MESSAGES}, $ENV{LANG}) {
        next unless defined $v && length $v && $v ne 'C' && $v ne 'POSIX';
        my ($c) = lc($v) =~ /^([a-z]{2,3})/;
        return $c if $c && $PACK{$c};
        return 'en';
    }
    return $DEFAULT;
}

# Convierte "english", "Espanol", "pt", "auto"... en un codigo valido o undef.
sub resolve {
    my ($spec) = @_;
    my $s = _norm($spec);
    return undef unless length $s;
    return auto_language() if $s eq 'auto';
    return $s if $PACK{$s};
    return $ALIAS{$s} if $ALIAS{$s} && $PACK{ $ALIAS{$s} };
    for my $c (@ORDER) { return $c if _norm($PACK{$c}{name}) eq $s }
    (my $short = $s) =~ s/[-_].*$//;
    return $short if $PACK{$short};
    return undef;
}

sub default_language { return (defined $CONFIG_LANG && resolve($CONFIG_LANG)) || $DEFAULT }

sub set_language {
    my ($code) = @_;
    $code = resolve($code);
    return 0 unless $code;
    $lang = $code;
    return 1;
}

# ---- traduccion -------------------------------------------------------
sub _exact {
    my ($s, $code) = @_;
    my $p = $PACK{$code} or return undef;
    return $p->{map}{$s};
}

sub _fill {
    my ($tpl, $caps, $code) = @_;
    my $next = 0;
    $tpl =~ s{\{(\d*|#)\}}{
        my $i = ($1 =~ /^\d+$/) ? $1 - 1 : $next++;
        my $c = $caps->[$i] // '';
        _part($c, $code)
    }ge;
    return $tpl;
}

# Traduce un trozo capturado (p. ej. "todo el documento") si se conoce; si no, lo deja igual.
sub _part {
    my ($c, $code) = @_;
    return $c unless length $c;
    my ($lead, $core, $trail) = $c =~ /^(\s*)(.*?)(\s*)$/s;
    return $c unless length $core;
    my $x = _exact($core, $code) // _exact($core, 'en');
    if (!defined $x) {                                  # un nivel de plantillas (p. ej. "Linea 5")
        my $p = $PACK{$code};
        for my $tm (@{ _templates($p) }) {
            my @c = $core =~ $tm->[0] or next;
            $x = _fill($tm->[1], \@c, $code); last;
        }
    }
    return defined $x ? "$lead$x$trail" : $c;
}

sub _lookup {
    my ($s, $code) = @_;
    my $p = $PACK{$code} or return undef;
    my $t = $p->{map}{$s};
    return $t if defined $t;
    for my $tm (@{ _templates($p) }) {
        my @c = $s =~ $tm->[0] or next;
        return _fill($tm->[1], \@c, $code);
    }
    return undef;
}

# Traduce un texto visible. Respeta los espacios del principio y del final.
sub t {
    my ($s) = @_;
    return $s if !defined $s || !length $s || $lang eq 'es';
    my $c = $CACHE{$lang}{$s};
    return $c if defined $c;
    my ($lead, $core, $trail) = $s =~ /^(\s*)(.*?)(\s*)$/s;
    my $out = $s;
    if (length $core) {
        my $x = _lookup($core, $lang);
        $x = _lookup($core, 'en') if !defined $x && $lang ne 'en';
        $out = "$lead$x$trail" if defined $x;
    }
    $CACHE{$lang}{$s} = $out if keys %{ $CACHE{$lang} || {} } < 20000;
    return $out;
}

# ?Respuesta afirmativa a una pregunta s/N, en cualquier idioma incluido?
sub yes {
    my ($a) = @_;
    return lc($a // '') =~ /^(?:s|si|sí|y|yes|sim|oui|o|ja|j)$/ ? 1 : 0;
}

# Escribe un paquete en blanco con todos los textos en espanol (para traducir).
sub export_template {
    my ($path, $code, $name, $ref_lang) = @_;
    open my $fh, '>:encoding(UTF-8)', $path or return 0;
    print {$fh} "# Paquete de idioma de edit.pl\n# Formato: texto en espanol $SEP traduccion\n"
              . "# Use {} (o {1}, {2}) para los datos variables, igual que en el texto original.\n"
              . "# Las lineas sin traduccion se muestran en ingles (o en espanol).\n"
              . "code: $code\nname: $name\n\n";
    my $ref = $PACK{ $ref_lang || 'en' };
    for my $k (sort keys %{ $PACK{en}{map} }) {
        my $v = $ref ? ($ref->{map}{$k} // '') : '';
        print {$fh} "$k $SEP $v\n";
    }
    close $fh;
    return 1;
}

# ---- preferencias persistentes -----------------------------------------
# Archivo "clave = valor". Solo se guardan las claves que el editor gestiona (hoy: language);
# las demas lineas se conservan tal cual.
our @MANAGED = ('language');

sub prefs_read {
    my %h;
    return %h unless defined $PREFS_PATH && -f $PREFS_PATH;
    open my $fh, '<:encoding(UTF-8)', $PREFS_PATH or return %h;
    while (my $l = <$fh>) {
        chomp $l; $l =~ s/\r$//;
        $h{ lc $1 } = $2 if $l =~ /^\s*([A-Za-z_][\w.]*)\s*=\s*(.*?)\s*$/;
    }
    close $fh;
    return %h;
}

sub _prefs_lines {
    my @keep;
    if (defined $PREFS_PATH && -f $PREFS_PATH && open(my $fh, '<:encoding(UTF-8)', $PREFS_PATH)) {
        while (my $l = <$fh>) { chomp $l; push @keep, $l }
        close $fh;
    }
    return @keep;
}

# Escribe/actualiza claves (hash). Devuelve (1) o (0, error).
sub prefs_write {
    my (%set) = @_;
    return (0, 'sin ruta de preferencias') unless defined $PREFS_PATH && length $PREFS_PATH;
    my @lines = _prefs_lines();
    my %done;
    for my $l (@lines) {
        if ($l =~ /^\s*([A-Za-z_][\w.]*)\s*=/ && exists $set{ lc $1 }) { $l = lc($1) . " = $set{lc $1}"; $done{ lc $1 } = 1 }
    }
    push @lines, map { "$_ = $set{$_}" } grep { !$done{$_} } sort keys %set;
    unshift @lines, '# Preferencias de edit.pl (las cambia el propio editor; "reset" las borra)' unless @lines && $lines[0] =~ /^#/;
    return _prefs_save(\@lines);
}

sub _prefs_save {
    my ($lines) = @_;
    require File::Basename; require File::Path;
    my $dir = File::Basename::dirname($PREFS_PATH);
    eval { File::Path::make_path($dir) unless -d $dir; 1 } or return (0, "no se pudo crear $dir");
    my $tmp = "$PREFS_PATH.tmp-$$";
    open(my $fh, '>:encoding(UTF-8)', $tmp) or return (0, "no se pudo escribir $tmp: $!");
    print {$fh} join("\n", @$lines), "\n";
    close $fh or do { unlink $tmp; return (0, "error al cerrar $tmp") };
    rename($tmp, $PREFS_PATH) or do { my $e = $!; unlink $tmp; return (0, "no se pudo reemplazar $PREFS_PATH: $e") };
    return (1);
}

# Quita solo las claves gestionadas. Devuelve el numero de claves borradas.
sub prefs_reset {
    return 0 unless defined $PREFS_PATH && -f $PREFS_PATH;
    my %m = map { $_ => 1 } @MANAGED;
    my @lines = _prefs_lines(); my $removed = 0; my @keep;
    for my $l (@lines) {
        if ($l =~ /^\s*([A-Za-z_][\w.]*)\s*=/ && $m{ lc $1 }) { $removed++; next }
        push @keep, $l;
    }
    if (!grep { /\S/ && !/^\s*#/ } @keep) { unlink $PREFS_PATH; return $removed }   # no queda nada: se borra el archivo
    _prefs_save(\@keep);
    return $removed;
}

}  # I18n

I18n::load_builtin(<<'END_LANG_DATA');
#cols: es en pt
ARCHIVO ¦ FILE ¦ ARQUIVO
Guardar ¦ Save ¦ Salvar
Guardar como... ¦ Save as... ¦ Salvar como...
Salir (pregunta si hay cambios sin guardar) ¦ Quit (asks if there are unsaved changes) ¦ Sair (pergunta se há alterações não salvas)
Recuperacion ¦ Recovery ¦ Recuperação
Autoguardado centralizado; se ofrece al reiniciar ¦ Centralized autosave; offered on restart ¦ Salvamento automático centralizado; oferecido ao reiniciar
Ruta ¦ Path ¦ Caminho
EDIT_RECOVERY_DIR o --recovery-dir DIRECTORIO ¦ EDIT_RECOVERY_DIR or --recovery-dir DIRECTORY ¦ EDIT_RECOVERY_DIR ou --recovery-dir DIRETÓRIO
Paleta de comandos ¦ Command palette ¦ Paleta de comandos
Pegar portapapeles del sistema o usar la copia interna; wl-clipboard, xclip o xsel ¦ Paste the system clipboard or use the internal copy; wl-clipboard, xclip or xsel ¦ Colar a área de transferência do sistema ou usar a cópia interna; wl-clipboard, xclip ou xsel
Abrir en modo solo lectura ¦ Open in read-only mode ¦ Abrir em modo somente leitura
XDG_CONFIG_HOME/perl-editor/config o --config ¦ XDG_CONFIG_HOME/perl-editor/config or --config ¦ XDG_CONFIG_HOME/perl-editor/config ou --config
Pestanas ¦ Tabs ¦ Abas
F5: tab RUTA; F5: next para cambiar ¦ F5: tab PATH; F5: next to switch ¦ F5: tab CAMINHO; F5: next para alternar
Panel de archivos: abrir y enfocar (cerrar si ya tiene el foco) ¦ File panel: open and focus (close if it already has focus) ¦ Painel de arquivos: abrir e focar (fechar se já tiver o foco)
PANEL DE ARCHIVOS ¦ FILE PANEL ¦ PAINEL DE ARQUIVOS
Arriba / Abajo ¦ Up / Down ¦ Cima / Baixo
Mover la seleccion (tambien Re Pag, Av Pag, Inicio, Fin) ¦ Move the selection (also Page Up, Page Down, Home, End) ¦ Mover a seleção (também Page Up, Page Down, Home, End)
Enter / Derecha ¦ Enter / Right ¦ Enter / Direita
Abrir el archivo o desplegar la carpeta ¦ Open the file or expand the folder ¦ Abrir o arquivo ou expandir a pasta
Izquierda ¦ Left ¦ Esquerda
Contraer la carpeta o ir a la carpeta contenedora ¦ Collapse the folder or go to the parent folder ¦ Recolher a pasta ou ir para a pasta pai
Retroceso ¦ Backspace ¦ Backspace
Subir a la carpeta superior ¦ Go up to the parent folder ¦ Subir para a pasta superior
Buscar por nombre mientras escribes (sin tildes ni mayusculas; * ? carpeta/nombre) ¦ Search by name as you type (accent- and case-insensitive; * ? folder/name) ¦ Buscar por nome enquanto digita (sem acentos nem maiúsculas; * ? pasta/nome)
Buscar texto dentro de los archivos (Enter busca; Enter abre en esa linea) ¦ Search text inside files (Enter searches; Enter opens at that line) ¦ Buscar texto dentro dos arquivos (Enter busca; Enter abre naquela linha)
en la busqueda ¦ in the search ¦ na busca
Tab nombre/contenido, flechas mueven los resultados, Esc vuelve ¦ Tab name/content, arrows move through results, Esc goes back ¦ Tab nome/conteúdo, setas movem os resultados, Esc volta
Nuevo archivo / nueva carpeta (en la carpeta seleccionada) ¦ New file / new folder (in the selected folder) ¦ Novo arquivo / nova pasta (na pasta selecionada)
Renombrar ¦ Rename ¦ Renomear
x  o  Supr ¦ x  or  Del ¦ x  ou  Del
Borrar (confirma; solo archivos y carpetas vacias) ¦ Delete (asks for confirmation; only files and empty folders) ¦ Excluir (pede confirmação; somente arquivos e pastas vazias)
Ir a una carpeta escribiendo la ruta (acepta ~) ¦ Go to a folder by typing the path (accepts ~) ¦ Ir para uma pasta digitando o caminho (aceita ~)
Ubicar en el arbol el archivo que se edita ¦ Locate the file being edited in the tree ¦ Localizar na árvore o arquivo em edição
Copiar la ruta (se pega con Ctrl+U) ¦ Copy the path (paste with Ctrl+U) ¦ Copiar o caminho (cole com Ctrl+U)
Ordenar: nombre, fecha, tamano ¦ Sort: name, date, size ¦ Ordenar: nome, data, tamanho
Ancho del panel: menos / mas / automatico ¦ Panel width: narrower / wider / automatic ¦ Largura do painel: menor / maior / automática
Mostrar / ocultar archivos ocultos ¦ Show / hide hidden files ¦ Mostrar / ocultar arquivos ocultos
Actualizar el listado ¦ Refresh the listing ¦ Atualizar a listagem
Esta ayuda ¦ This help ¦ Esta ajuda
Modo de pantalla (Curses ancha, dibujo directo o ASCII) ¦ Screen mode (wide Curses, direct drawing or ASCII) ¦ Modo de tela (Curses largo, desenho direto ou ASCII)
Paleta de comandos (tambien con el foco en el panel) ¦ Command palette (also with focus on the panel) ¦ Paleta de comandos (também com o foco no painel)
Volver al editor sin cerrar el panel ¦ Return to the editor without closing the panel ¦ Voltar ao editor sem fechar o painel
Abrir el panel desde la paleta de comandos ¦ Open the panel from the command palette ¦ Abrir o painel pela paleta de comandos
panel_key = ctrl+LETRA ; panel_open = yes ; panel_unicode / panel_overlay = auto|yes|no ¦ panel_key = ctrl+LETTER ; panel_open = yes ; panel_unicode / panel_overlay = auto|yes|no ¦ panel_key = ctrl+LETRA ; panel_open = yes ; panel_unicode / panel_overlay = auto|yes|no
panel_show_hidden = yes   el panel arranca mostrando archivos ocultos ¦ panel_show_hidden = yes   the panel starts showing hidden files ¦ panel_show_hidden = yes   o painel inicia mostrando arquivos ocultos
search_hidden = yes|no|follow   la busqueda incluye ocultos (follow: segun la tecla .) ¦ search_hidden = yes|no|follow   search includes hidden files (follow: per the . key) ¦ search_hidden = yes|no|follow   a busca inclui ocultos (follow: conforme a tecla .)
open_in_tabs = yes|no   no: reutiliza la pestana actual si no tiene cambios ¦ open_in_tabs = yes|no   no: reuse the current tab if it has no changes ¦ open_in_tabs = yes|no   no: reutiliza a aba atual se não tiver alterações
MOVERSE ¦ MOVING AROUND ¦ MOVIMENTAÇÃO
Flechas ¦ Arrows ¦ Setas
Mover el cursor ¦ Move the cursor ¦ Mover o cursor
Inicio / fin de la linea ¦ Start / end of the line ¦ Início / fim da linha
Re Pag / Av Pag ¦ Page Up / Page Down ¦ Page Up / Page Down
Subir / bajar una pagina ¦ Up / down one page ¦ Subir / descer uma página
Ir al inicio del archivo ¦ Go to the start of the file ¦ Ir para o início do arquivo
Ir al final del archivo ¦ Go to the end of the file ¦ Ir para o fim do arquivo
Ir a un numero de linea ¦ Go to a line number ¦ Ir para um número de linha
BUSCAR ¦ SEARCH ¦ BUSCAR
Buscar texto; usa re:patron para expresiones regulares ¦ Search text; use re:pattern for regular expressions ¦ Buscar texto; use re:padrão para expressões regulares
Siguiente coincidencia ¦ Next match ¦ Próxima ocorrência
Coincidencia anterior ¦ Previous match ¦ Ocorrência anterior
Reemplazar literal o regex: todas / confirmando / una sola ¦ Replace literal or regex: all / confirming / just one ¦ Substituir literal ou regex: todas / confirmando / só uma
re:patron ¦ re:pattern ¦ re:padrão
Activa regex; los grupos se pueden usar como $1, $2 en reemplazo ¦ Enables regex; groups can be used as $1, $2 in the replacement ¦ Ativa regex; os grupos podem ser usados como $1, $2 na substituição
SELECCION ¦ SELECTION ¦ SELEÇÃO
Seleccionar todo ¦ Select all ¦ Selecionar tudo
Marcar inicio; mueve el cursor para extenderla ¦ Mark the start; move the cursor to extend it ¦ Marcar o início; mova o cursor para estendê-la
Cancelar la seleccion ¦ Cancel the selection ¦ Cancelar a seleção
Copiar (la linea si no hay seleccion) ¦ Copy (the line if there is no selection) ¦ Copiar (a linha se não houver seleção)
Cortar (la linea si no hay seleccion) ¦ Cut (the line if there is no selection) ¦ Recortar (a linha se não houver seleção)
Pegar ¦ Paste ¦ Colar
Portapapeles ¦ Clipboard ¦ Área de transferência
Conserva UTF-8 y saltos; Ctrl+U pega internamente ¦ Keeps UTF-8 and line breaks; Ctrl+U pastes internally ¦ Mantém UTF-8 e quebras de linha; Ctrl+U cola internamente
(escribir) ¦ (type) ¦ (digitar)
Con seleccion activa, reemplaza el texto ¦ With an active selection, it replaces the text ¦ Com seleção ativa, substitui o texto
EDICION ¦ EDITING ¦ EDIÇÃO
Deshacer / rehacer ¦ Undo / redo ¦ Desfazer / refazer
Duplicar linea o bloque ¦ Duplicate line or block ¦ Duplicar linha ou bloco
Borrar linea o bloque ¦ Delete line or block ¦ Excluir linha ou bloco
Mover linea o bloque arriba / abajo ¦ Move line or block up / down ¦ Mover linha ou bloco para cima / baixo
Plegar / desplegar bloque actual ¦ Fold / unfold the current block ¦ Recolher / expandir o bloco atual
Desplegar todo el archivo ¦ Unfold the whole file ¦ Expandir todo o arquivo
Plegar bloques principales ¦ Fold top-level blocks ¦ Recolher blocos principais
Plegar todos los bloques ¦ Fold all blocks ¦ Recolher todos os blocos
Insertar 4 espacios (indenta el bloque si hay seleccion) ¦ Insert 4 spaces (indents the block if there is a selection) ¦ Inserir 4 espaços (indenta o bloco se houver seleção)
Quitar sangria (linea o bloque) ¦ Remove indentation (line or block) ¦ Remover indentação (linha ou bloco)
Comentar / descomentar segun la extension ¦ Comment / uncomment according to the extension ¦ Comentar / descomentar conforme a extensão
Poner/quitar marcador en la linea ¦ Set / remove a bookmark on the line ¦ Colocar / remover marcador na linha
Ir al siguiente marcador ¦ Go to the next bookmark ¦ Ir para o próximo marcador
Autocompletar; repetir recorre sugerencias ¦ Autocomplete; repeat to cycle through suggestions ¦ Autocompletar; repita para percorrer as sugestões
Ordenar líneas seleccionadas ¦ Sort selected lines ¦ Ordenar linhas selecionadas
Cambiar la línea a mayúsculas/minúsculas ¦ Change the line to uppercase/lowercase ¦ Mudar a linha para maiúsculas/minúsculas
Ir al delimitador coincidente ¦ Go to the matching delimiter ¦ Ir para o delimitador correspondente
Definicion ¦ Definition ¦ Definição
F5 y escribir def, luego el nombre ¦ F5 and type def, then the name ¦ F5 e digite def, depois o nome
Quitar espacios al final de las lineas ¦ Remove trailing spaces from the lines ¦ Remover espaços no final das linhas
GUIAS DE SANGRIA ¦ INDENT GUIDES ¦ GUIAS DE INDENTAÇÃO
Mostrar / ocultar las guias SOLO en el archivo actual ¦ Show / hide the guides ONLY in the current file ¦ Mostrar / ocultar as guias SOMENTE no arquivo atual
Ver si hay guias y por que regla; guides on / off / auto ¦ See whether there are guides and by which rule; guides on / off / auto ¦ Ver se há guias e por qual regra; guides on / off / auto
Sin guias ¦ No guides ¦ Sem guias
Texto corriente: .txt .log .md .csv .rst, README, LICENSE, COPYING... ¦ Plain text: .txt .log .md .csv .rst, README, LICENSE, COPYING... ¦ Texto corrido: .txt .log .md .csv .rst, README, LICENSE, COPYING...
Con guias ¦ With guides ¦ Com guias
Codigo y todo lo demas (Perl, Python, JSON, shell, HTML...) ¦ Code and everything else (Perl, Python, JSON, shell, HTML...) ¦ Código e todo o resto (Perl, Python, JSON, shell, HTML...)
guides_off = .conf, NOTAS, *.cfg   (tipos que NO llevan guias) ¦ guides_off = .conf, NOTES, *.cfg   (types that get NO guides) ¦ guides_off = .conf, NOTAS, *.cfg   (tipos que NÃO têm guias)
guides_on = .md, Makefile          (tipos que SI; ganan a guides_off) ¦ guides_on = .md, Makefile          (types that DO; win over guides_off) ¦ guides_on = .md, Makefile          (tipos que TÊM; vencem guides_off)
guides_defaults = no   ignora la lista interna de texto corriente ¦ guides_defaults = no   ignores the internal plain-text list ¦ guides_defaults = no   ignora a lista interna de texto corrido
guides_unnamed = yes   guias en el documento sin nombre ¦ guides_unnamed = yes   guides in the unnamed document ¦ guides_unnamed = yes   guias no documento sem nome
indent_guides = no     sin guias salvo guides_on o Ctrl+B ¦ indent_guides = no     no guides except guides_on or Ctrl+B ¦ indent_guides = no     sem guias exceto guides_on ou Ctrl+B
Formato ¦ Format ¦ Formato
.ext = extension | NOMBRE = nombre (README o README.md) | *.log.* = patron ¦ .ext = extension | NAME = name (README or README.md) | *.log.* = pattern ¦ .ext = extensão | NOME = nome (README ou README.md) | *.log.* = padrão
Orden ¦ Order ¦ Ordem
guides_on > guides_off > lista interna > sin nombre > indent_guides ¦ guides_on > guides_off > internal list > unnamed > indent_guides ¦ guides_on > guides_off > lista interna > sem nome > indent_guides
VISTA E INFORMACION ¦ VIEW AND INFORMATION ¦ VISTA E INFORMAÇÃO
Mostrar / ocultar numeros de linea ¦ Show / hide line numbers ¦ Mostrar / ocultar números de linha
Guias de sangria del archivo actual (ver GUIAS DE SANGRIA) ¦ Indent guides of the current file (see INDENT GUIDES) ¦ Guias de indentação do arquivo atual (veja GUIAS DE INDENTAÇÃO)
Estadisticas: lineas, palabras, caracteres ¦ Statistics: lines, words, characters ¦ Estatísticas: linhas, palavras, caracteres
RESALTADO DE SINTAXIS ¦ SYNTAX HIGHLIGHTING ¦ DESTAQUE DE SINTAXE
Automatico ¦ Automatic ¦ Automático
Lenguaje por extension, nombre o #! (Perl, Bash, Python, JS/TS, C/C++, Java, Go, Rust, SQL, JSON, YAML, TOML, INI, HTML, XML, CSS, Markdown, diff, Makefile, Dockerfile) ¦ Language by extension, name or #! (Perl, Bash, Python, JS/TS, C/C++, Java, Go, Rust, SQL, JSON, YAML, TOML, INI, HTML, XML, CSS, Markdown, diff, Makefile, Dockerfile) ¦ Linguagem por extensão, nome ou #! (Perl, Bash, Python, JS/TS, C/C++, Java, Go, Rust, SQL, JSON, YAML, TOML, INI, HTML, XML, CSS, Markdown, diff, Makefile, Dockerfile)
Forzar lenguaje X; auto, on, off, list ¦ Force language X; auto, on, off, list ¦ Forçar a linguagem X; auto, on, off, list
Cambiar tema de colores (default, light, mono) ¦ Change the color theme (default, light, mono) ¦ Mudar o tema de cores (default, light, mono)
Parejas coloreadas por nivel o por tipo ( ) [ ] { } ¦ Bracket pairs colored by level or by type ( ) [ ] { } ¦ Pares coloridos por nível ou por tipo ( ) [ ] { }
Resaltar la linea actual ¦ Highlight the current line ¦ Destacar a linha atual
Subrayar otras apariciones de la palabra bajo el cursor ¦ Underline other occurrences of the word under the cursor ¦ Sublinhar outras ocorrências da palavra sob o cursor
Marcar espacios y tabuladores al final de linea ¦ Mark spaces and tabs at the end of the line ¦ Marcar espaços e tabulações no final da linha
Autocierre de ( [ { " ' ` y Enter entre llaves ¦ Auto-close ( [ { " ' ` and Enter between braces ¦ Fechamento automático de ( [ { " ' ` e Enter entre chaves
Saltar al delimitador pareja (ignora cadenas y comentarios) ¦ Jump to the matching delimiter (ignores strings and comments) ¦ Saltar para o delimitador correspondente (ignora strings e comentários)
Error en rojo ¦ Error in red ¦ Erro em vermelho
Delimitador sin pareja, cadena sin cerrar, valor invalido (JSON) ¦ Unmatched delimiter, unclosed string, invalid value (JSON) ¦ Delimitador sem par, string não fechada, valor inválido (JSON)
Configuracion ¦ Configuration ¦ Configuração
syntax, syntax_theme, syntax_color.CLASE, syntax_assoc, bracket_colors, auto_pair, cursor_line ¦ syntax, syntax_theme, syntax_color.CLASS, syntax_assoc, bracket_colors, auto_pair, cursor_line ¦ syntax, syntax_theme, syntax_color.CLASSE, syntax_assoc, bracket_colors, auto_pair, cursor_line
Linea de comandos ¦ Command line ¦ Linha de comando
--highlight ARCHIVO (vuelca ANSI), --syntax LENGUAJE, --list-syntax ¦ --highlight FILE (dumps ANSI), --syntax LANGUAGE, --list-syntax ¦ --highlight ARQUIVO (gera ANSI), --syntax LINGUAGEM, --list-syntax
COMANDOS DE F5 (escriba help) ¦ F5 COMMANDS (type help) ¦ COMANDOS DO F5 (digite help)
Guardar (pide nombre si no tiene) ¦ Save (asks for a name if it has none) ¦ Salvar (pede o nome se não tiver)
Guardar con otro nombre ¦ Save under another name ¦ Salvar com outro nome
Ir a la linea N (sin N la pregunta) ¦ Go to line N (asks for it if N is missing) ¦ Ir para a linha N (pergunta se faltar N)
Inicio / final del documento ¦ Start / end of the document ¦ Início / fim do documento
Abrir un archivo en una pestana nueva ¦ Open a file in a new tab ¦ Abrir um arquivo em uma nova aba
Cambiar a la siguiente pestana ¦ Switch to the next tab ¦ Mudar para a próxima aba
Abrir el panel de archivos ¦ Open the file panel ¦ Abrir o painel de arquivos
Ver los archivos abiertos recientemente ¦ See recently opened files ¦ Ver os arquivos abertos recentemente
Recargar el archivo desde disco ¦ Reload the file from disk ¦ Recarregar o arquivo do disco
Insertar un archivo en el cursor ¦ Insert a file at the cursor ¦ Inserir um arquivo no cursor
Ruta, tamano, permisos y estado del archivo ¦ Path, size, permissions and state of the file ¦ Caminho, tamanho, permissões e estado do arquivo
Lineas, palabras y caracteres ¦ Lines, words and characters ¦ Linhas, palavras e caracteres
Modo de pantalla y locale ¦ Screen mode and locale ¦ Modo de tela e locale
Ultimos mensajes de estado ¦ Latest status messages ¦ Últimas mensagens de estado
Plegar el bloque actual / desplegar todo ¦ Fold the current block / unfold everything ¦ Recolher o bloco atual / expandir tudo
Plegar bloques principales / todos ¦ Fold top-level blocks / all ¦ Recolher blocos principais / todos
Poner o quitar marcador / ir al siguiente ¦ Set or remove a bookmark / go to the next one ¦ Colocar ou remover marcador / ir para o próximo
Ir a la definicion de una funcion o clase ¦ Go to the definition of a function or class ¦ Ir para a definição de uma função ou classe
Saltar a la pareja del delimitador ¦ Jump to the matching delimiter ¦ Saltar para o delimitador correspondente
Comentar o descomentar linea o seleccion ¦ Comment or uncomment line or selection ¦ Comentar ou descomentar linha ou seleção
Quitar espacios al final de TODAS las lineas ¦ Remove trailing spaces from ALL lines ¦ Remover espaços no final de TODAS as linhas
Linea actual a mayusculas / minusculas ¦ Current line to uppercase / lowercase ¦ Linha atual para maiúsculas / minúsculas
Linea o seleccion en formato Titulo ¦ Line or selection in Title Case ¦ Linha ou seleção em formato Título
Ordenar la seleccion A-Z ¦ Sort the selection A-Z ¦ Ordenar a seleção A-Z
Orden inverso / numerico / sin duplicados ¦ Reverse / numeric / without duplicates order ¦ Ordem inversa / numérica / sem duplicadas
Invertir el orden de las lineas ¦ Reverse the order of the lines ¦ Inverter a ordem das linhas
Quitar repetidas consecutivas / todas ¦ Remove consecutive duplicates / all duplicates ¦ Remover repetidas consecutivas / todas
Quitar lineas vacias / compactarlas ¦ Remove empty lines / collapse them ¦ Remover linhas vazias / compactá-las
Duplicar la linea o la seleccion ¦ Duplicate the line or the selection ¦ Duplicar a linha ou a seleção
Unir lineas en una sola ¦ Join lines into a single one ¦ Unir linhas em uma só
Reformatear el parrafo a N columnas (72) ¦ Reflow the paragraph to N columns (72) ¦ Reformatar o parágrafo em N colunas (72)
Tabuladores a espacios / espacios a tabuladores ¦ Tabs to spaces / spaces to tabs ¦ Tabulações para espaços / espaços para tabulações
Insertar fecha, hora o ambas ¦ Insert date, time or both ¦ Inserir data, hora ou ambas
Copiar todo el documento al portapapeles ¦ Copy the whole document to the clipboard ¦ Copiar todo o documento para a área de transferência
Importar el portapapeles del sistema ¦ Import the system clipboard ¦ Importar a área de transferência do sistema
Mostrar u ocultar numeros de linea ¦ Show or hide line numbers ¦ Mostrar ou ocultar números de linha
Ancho del tabulador (1-16) ¦ Tab width (1-16) ¦ Largura da tabulação (1-16)
Alternar ajuste de linea (soft-wrap) ¦ Toggle line wrapping (soft-wrap) ¦ Alternar a quebra visual de linha (soft-wrap)
Guias de sangria en este archivo ¦ Indent guides in this file ¦ Guias de indentação neste arquivo
Alternar solo lectura ¦ Toggle read-only ¦ Alternar somente leitura
export FORMATO ¦ export FORMAT ¦ export FORMATO
Exportar: txt html md rtf ansi json pdf ¦ Export: txt html md rtf ansi json pdf ¦ Exportar: txt html md rtf ansi json pdf
Lista de formatos de exportacion ¦ List of export formats ¦ Lista de formatos de exportação
Resaltado: lenguaje, tema, parejas por nivel o tipo ¦ Highlighting: language, theme, pairs by level or type ¦ Destaque: linguagem, tema, pares por nível ou tipo
Linea actual / autocierre (on|off) ¦ Current line / auto-close (on|off) ¦ Linha atual / fechamento automático (on|off)
Palabra bajo el cursor / espacios finales (on|off) ¦ Word under the cursor / trailing spaces (on|off) ¦ Palavra sob o cursor / espaços finais (on|off)
Resaltar la pareja bajo el cursor (on|off) ¦ Highlight the pair under the cursor (on|off) ¦ Destacar o par sob o cursor (on|off)
Con una seleccion, Ctrl+/, Ctrl+D, Ctrl+K, Ctrl+P y Ctrl+O ¦ With a selection, Ctrl+/, Ctrl+D, Ctrl+K, Ctrl+P and Ctrl+O ¦ Com uma seleção, Ctrl+/, Ctrl+D, Ctrl+K, Ctrl+P e Ctrl+O
actuan sobre todo el bloque de lineas seleccionado. ¦ act on the whole block of selected lines. ¦ atuam sobre todo o bloco de linhas selecionado.
Las guias de sangria resaltan (negrita) el nivel del cursor y no se ¦ Indent guides highlight (bold) the cursor's level and are not ¦ As guias de indentação destacam (negrito) o nível do cursor e não são
dibujan en texto corriente (.txt, .log, README...); ver GUIAS DE SANGRIA. ¦ drawn in plain text (.txt, .log, README...); see INDENT GUIDES. ¦ desenhadas em texto corrido (.txt, .log, README...); veja GUIAS DE INDENTAÇÃO.
Ctrl+C no interrumpe el programa: el editor usa modo raw. ¦ Ctrl+C does not interrupt the program: the editor uses raw mode. ¦ Ctrl+C não interrompe o programa: o editor usa modo raw.
Si tu terminal no envia Ctrl+6, usa F8 para marcar seleccion. ¦ If your terminal does not send Ctrl+6, use F8 to mark a selection. ¦ Se o seu terminal não envia Ctrl+6, use F8 para marcar a seleção.
Error al abrir: {} ¦ Error opening: {} ¦ Erro ao abrir: {}
Archivo abierto: {} ¦ File opened: {} ¦ Arquivo aberto: {}
Pestana abierta: {} ¦ Tab opened: {} ¦ Aba aberta: {}
No hay otras pestanas ¦ There are no other tabs ¦ Não há outras abas
Pestana: {} ¦ Tab: {} ¦ Aba: {}
[Sin nombre] ¦ [Unnamed] ¦ [Sem nome]
Pestana abierta (el archivo anterior tiene cambios sin guardar): {} ¦ Tab opened (the previous file has unsaved changes): {} ¦ Aba aberta (o arquivo anterior tem alterações não salvas): {}
Bloque desplegado ¦ Block unfolded ¦ Bloco expandido
Bloque plegado ¦ Block folded ¦ Bloco recolhido
No hay bloque plegable en esta linea ¦ No foldable block on this line ¦ Não há bloco recolhível nesta linha
Todo desplegado ¦ Everything unfolded ¦ Tudo expandido
Bloques principales plegados ¦ Top-level blocks folded ¦ Blocos principais recolhidos
Todos los bloques plegados ¦ All blocks folded ¦ Todos os blocos recolhidos
Hay una recuperacion mas reciente. ¿Restaurarla? (s/N): ¦ A more recent recovery exists. Restore it? (y/N): ¦ Existe uma recuperação mais recente. Restaurá-la? (s/N):
Cambios recuperados; guarda para conservarlos ¦ Changes recovered; save to keep them ¦ Alterações recuperadas; salve para mantê-las
Deshecho ¦ Undone ¦ Desfeito
Nada que deshacer ¦ Nothing to undo ¦ Nada para desfazer
Rehecho ¦ Redone ¦ Refeito
Nada que rehacer ¦ Nothing to redo ¦ Nada para refazer
Nombre del archivo a guardar: ¦ File name to save: ¦ Nome do arquivo a salvar:
No se guarda sobre un enlace simbolico: {} ¦ Not saving over a symbolic link: {} ¦ Não é salvo sobre um link simbólico: {}
Error al crear temporal: {} ¦ Error creating temporary file: {} ¦ Erro ao criar arquivo temporário: {}
Error al escribir temporal: {} ¦ Error writing temporary file: {} ¦ Erro ao gravar arquivo temporário: {}
No se pudieron conservar propietario/permisos: {} ¦ Could not preserve owner/permissions: {} ¦ Não foi possível manter proprietário/permissões: {}
Error al reemplazar el archivo: {} ¦ Error replacing the file: {} ¦ Erro ao substituir o arquivo: {}
Guardado en {} ¦ Saved to {} ¦ Salvo em {}
Buscar (prefijo re: para regex): ¦ Search (prefix re: for regex): ¦ Buscar (prefixo re: para regex):
Expresion regular invalida ¦ Invalid regular expression ¦ Expressão regular inválida
Encontrado en linea {} ¦ Found on line {} ¦ Encontrado na linha {}
"{}" no encontrado ¦ "{}" not found ¦ "{}" não encontrado
Reemplazar con: ¦ Replace with: ¦ Substituir por:
Modo: [t]odas / [c]onfirmar cada una / [s]olo la siguiente (t/c/s): ¦ Mode: [a]ll / [c]onfirm each / [o]nly the next (a/c/o): ¦ Modo: [t]odas / [c]onfirmar cada uma / [s]ó a próxima (t/c/s):
Linea {#}: ¿reemplazar? (s/n/todas/q): ¦ Line {#}: replace? (y/n/all/q): ¦ Linha {#}: substituir? (s/n/todas/q):
Reemplazadas {#} ocurrencia ¦ Replaced {#} occurrence ¦ {#} ocorrência substituída
Reemplazadas {#} ocurrencias ¦ Replaced {#} occurrences ¦ {#} ocorrências substituídas
Linea {#} ¦ Line {#} ¦ Linha {#}
Definicion encontrada en linea {} ¦ Definition found on line {} ¦ Definição encontrada na linha {}
Definicion no encontrada: {} ¦ Definition not found: {} ¦ Definição não encontrada: {}
Sin sugerencias para {} ¦ No suggestions for {} ¦ Sem sugestões para {}
Sugerencia {}/{}: {} (Ctrl+Space otra) ¦ Suggestion {}/{}: {} (Ctrl+Space for another) ¦ Sugestão {}/{}: {} (Ctrl+Space outra)
Historial: {} ¦ History: {} ¦ Histórico: {}
Historial de mensajes vacio ¦ Message history is empty ¦ Histórico de mensagens vazio
Recientes: {} ¦ Recent: {} ¦ Recentes: {}
Sin archivos recientes ¦ No recent files ¦ Sem arquivos recentes
Soft-wrap activado ¦ Soft wrap enabled ¦ Quebra visual de linha ativada
Soft-wrap desactivado ¦ Soft wrap disabled ¦ Quebra visual de linha desativada
Solo lectura activado ¦ Read-only enabled ¦ Somente leitura ativado
Solo lectura desactivado ¦ Read-only disabled ¦ Somente leitura desativado
Colores de parejas por nivel activado ¦ Bracket colors by level enabled ¦ Cores de pares por nível ativadas
Colores de parejas por tipo activado ¦ Bracket colors by type enabled ¦ Cores de pares por tipo ativadas
Comando no reconocido (escriba help para ver la lista) ¦ Unknown command (type help to see the list) ¦ Comando não reconhecido (digite help para ver a lista)
Solo lectura: comando '{}' bloqueado (use el comando readonly para desactivarlo) ¦ Read-only: command '{}' is blocked (use the readonly command to turn it off) ¦ Somente leitura: comando '{}' bloqueado (use o comando readonly para desativá-lo)
Uso: goto N (numero de linea) ¦ Usage: goto N (line number) ¦ Uso: goto N (número da linha)
Inicio del documento ¦ Start of the document ¦ Início do documento
Final del documento ¦ End of the document ¦ Fim do documento
Numeros de linea activado ¦ Line numbers enabled ¦ Números de linha ativados
Numeros de linea desactivado ¦ Line numbers disabled ¦ Números de linha desativados
Ancho de tabulacion: {} ¦ Tab width: {} ¦ Largura da tabulação: {}
Uso: tabwidth N (de 1 a 16). Actual: {} ¦ Usage: tabwidth N (1 to 16). Current: {} ¦ Uso: tabwidth N (de 1 a 16). Atual: {}
Formatos de export: {} | export FORMATO [RUTA] [-n] [claro|oscuro|mono] ¦ Export formats: {} | export FORMAT [PATH] [-n] [light|dark|mono] ¦ Formatos de exportação: {} | export FORMATO [CAMINHO] [-n] [claro|escuro|mono]
{} | {} bytes | permisos {} | modificado {} | {} lineas | {} | {} ¦ {} | {} bytes | permissions {} | modified {} | {} lines | {} | {} ¦ {} | {} bytes | permissões {} | modificado {} | {} linhas | {} | {}
{} | aun no existe en disco | {} lineas | {} | {} ¦ {} | does not exist on disk yet | {} lines | {} | {} ¦ {} | ainda não existe no disco | {} linhas | {} | {}
sin sintaxis ¦ no syntax ¦ sem sintaxe
solo lectura ¦ read-only ¦ somente leitura
con cambios sin guardar ¦ with unsaved changes ¦ com alterações não salvas
sin cambios ¦ no changes ¦ sem alterações
Documento copiado ({} lineas){} ¦ Document copied ({} lines){} ¦ Documento copiado ({} linhas){}
al portapapeles del sistema ¦ to the system clipboard ¦ para a área de transferência do sistema
(solo copia interna) ¦ (internal copy only) ¦ (somente cópia interna)
Insertado: {} ¦ Inserted: {} ¦ Inserido: {}
Insertado: {} ({} lineas) ¦ Inserted: {} ({} lines) ¦ Inserido: {} ({} linhas)
Linea duplicada ¦ Line duplicated ¦ Linha duplicada
{#} lineas duplicadas ¦ {#} lines duplicated ¦ {#} linhas duplicadas
No hay lineas que unir ¦ There are no lines to join ¦ Não há linhas para unir
{#} lineas unidas ¦ {#} lines joined ¦ {#} linhas unidas
Texto en formato Titulo ¦ Text converted to Title Case ¦ Texto em formato Título
Sin cambios: ya estaba en formato Titulo ¦ No changes: it was already in Title Case ¦ Sem alterações: já estava em formato Título
{} ({}: {#} -> {#} lineas) ¦ {} ({}: {#} -> {#} lines) ¦ {} ({}: {#} -> {#} linhas)
Lineas invertidas ¦ Lines reversed ¦ Linhas invertidas
Repetidas consecutivas quitadas ¦ Consecutive duplicates removed ¦ Repetidas consecutivas removidas
Duplicadas quitadas ¦ Duplicates removed ¦ Duplicadas removidas
Lineas vacias quitadas ¦ Empty lines removed ¦ Linhas vazias removidas
Lineas vacias compactadas ¦ Empty lines collapsed ¦ Linhas vazias compactadas
Orden inverso aplicado ¦ Reverse order applied ¦ Ordem inversa aplicada
Orden numerico aplicado ¦ Numeric order applied ¦ Ordem numérica aplicada
Orden alfabetico sin duplicados ¦ Alphabetical order without duplicates ¦ Ordem alfabética sem duplicadas
Tabuladores convertidos en espacios ¦ Tabs converted to spaces ¦ Tabulações convertidas em espaços
Espacios iniciales convertidos en tabuladores ¦ Leading spaces converted to tabs ¦ Espaços iniciais convertidos em tabulações
seleccion ¦ selection ¦ seleção
todo el documento ¦ the whole document ¦ todo o documento
Sin cambios ({}) ¦ No changes ({}) ¦ Sem alterações ({})
Uso: fmt [N] con N entre 20 y 400 (por defecto 72) ¦ Usage: fmt [N] with N between 20 and 400 (default 72) ¦ Uso: fmt [N] com N entre 20 e 400 (padrão 72)
No hay parrafo en la linea actual ¦ There is no paragraph on the current line ¦ Não há parágrafo na linha atual
Texto reformateado a {#} columnas ¦ Text reformatted to {#} columns ¦ Texto reformatado em {#} colunas
Sin cambios: ya estaba a {#} columnas ¦ No changes: it was already at {#} columns ¦ Sem alterações: já estava em {#} colunas
No existe el archivo en disco para recargar ¦ The file does not exist on disk, so it cannot be reloaded ¦ O arquivo não existe no disco para recarregar
Se perderan los cambios sin guardar (Ctrl+Z los recupera). ¿Recargar desde disco? (s/N): ¦ Unsaved changes will be lost (Ctrl+Z recovers them). Reload from disk? (y/N): ¦ As alterações não salvas serão perdidas (Ctrl+Z as recupera). Recarregar do disco? (s/N):
Recarga cancelada ¦ Reload cancelled ¦ Recarga cancelada
Error al recargar: {} ¦ Error reloading: {} ¦ Erro ao recarregar: {}
Archivo recargado desde disco (Ctrl+Z recupera la version anterior) ¦ File reloaded from disk (Ctrl+Z restores the previous version) ¦ Arquivo recarregado do disco (Ctrl+Z recupera a versão anterior)
Guardar como: ¦ Save as: ¦ Salvar como:
Error: la ruta es un directorio: {} ¦ Error: the path is a directory: {} ¦ Erro: o caminho é um diretório: {}
Ya existe {}. ¿Sobrescribir? (s/N): ¦ {} already exists. Overwrite? (y/N): ¦ {} já existe. Sobrescrever? (s/N):
Se cancelo el guardado ¦ Save cancelled ¦ Salvamento cancelado
Insertar archivo: ¦ Insert file: ¦ Inserir arquivo:
Error: no existe el archivo: {} ¦ Error: the file does not exist: {} ¦ Erro: o arquivo não existe: {}
Error: sin permiso de lectura: {} ¦ Error: no read permission: {} ¦ Erro: sem permissão de leitura: {}
Error: el archivo supera 10 MB: {} ¦ Error: the file is larger than 10 MB: {} ¦ Erro: o arquivo excede 10 MB: {}
Error al leer {}: {} ¦ Error reading {}: {} ¦ Erro ao ler {}: {}
Error: parece un archivo binario: {} ¦ Error: it looks like a binary file: {} ¦ Erro: parece um arquivo binário: {}
Uso: export FORMATO [RUTA] [-n] [claro|oscuro|mono] | formatos: {} ¦ Usage: export FORMAT [PATH] [-n] [light|dark|mono] | formats: {} ¦ Uso: export FORMATO [CAMINHO] [-n] [claro|escuro|mono] | formatos: {}
Formato desconocido: {} ({}) ¦ Unknown format: {} ({}) ¦ Formato desconhecido: {} ({})
Error: no se exporta sobre el archivo abierto: {} ¦ Error: cannot export over the open file: {} ¦ Erro: não se exporta sobre o arquivo aberto: {}
Error: no existe el directorio: {} ¦ Error: the directory does not exist: {} ¦ Erro: o diretório não existe: {}
Error: no se escribe sobre un enlace simbolico: {} ¦ Error: will not write over a symbolic link: {} ¦ Erro: não se escreve sobre um link simbólico: {}
Exportacion cancelada ¦ Export cancelled ¦ Exportação cancelada
Error al exportar: {} ¦ Error exporting: {} ¦ Erro ao exportar: {}
sin datos ¦ no data ¦ sem dados
Error al escribir {}: {} ¦ Error writing {}: {} ¦ Erro ao gravar {}: {}
Exportado a {} ({}, {#} lineas{}, {#} KB) ¦ Exported to {} ({}, {#} lines{}, {#} KB) ¦ Exportado para {} ({}, {#} linhas{}, {#} KB)
, solo seleccion ¦ , selection only ¦ , somente a seleção
Lineas ordenadas ¦ Lines sorted ¦ Linhas ordenadas
Linea en mayusculas ¦ Line in uppercase ¦ Linha em maiúsculas
Linea en minusculas ¦ Line in lowercase ¦ Linha em minúsculas
{} activado ¦ {} enabled ¦ {} ativado
{} desactivado ¦ {} disabled ¦ {} desativado
Linea actual resaltada ¦ Current line highlight ¦ Linha atual destacada
Autocierre de delimitadores ¦ Auto-closing of delimiters ¦ Fechamento automático de delimitadores
Resaltado de la palabra bajo el cursor ¦ Highlight of the word under the cursor ¦ Destaque da palavra sob o cursor
Marca de espacios finales ¦ Trailing whitespace marks ¦ Marca de espaços finais
Resaltado de pareja ¦ Matching delimiter highlight ¦ Destaque do par de delimitadores
Sintaxis: {} | syntax LENGUAJE, auto, on, off, list ¦ Syntax: {} | syntax LANGUAGE, auto, on, off, list ¦ Sintaxe: {} | syntax LINGUAGEM, auto, on, off, list
desactivada ¦ disabled ¦ desativada
Lenguajes: {} ¦ Languages: {} ¦ Linguagens: {}
Sintaxis activada ¦ Syntax enabled ¦ Sintaxe ativada
Sintaxis desactivada ¦ Syntax disabled ¦ Sintaxe desativada
Sintaxis automatica activada ¦ Automatic syntax enabled ¦ Sintaxe automática ativada
Sintaxis: {} (manual) activado ¦ Syntax: {} (manual) enabled ¦ Sintaxe: {} (manual) ativada
Lenguaje desconocido: {} (syntax list) ¦ Unknown language: {} (syntax list) ¦ Linguagem desconhecida: {} (syntax list)
Tema: {} | disponibles: {} ¦ Theme: {} | available: {} ¦ Tema: {} | disponíveis: {}
Tema {} activado ¦ Theme {} enabled ¦ Tema {} ativado
Tema desconocido: {} ({}) ¦ Unknown theme: {} ({}) ¦ Tema desconhecido: {} ({})
Delimitador coincidente en linea {#} ¦ Matching delimiter on line {#} ¦ Delimitador correspondente na linha {#}
Cursor no esta sobre un delimitador ¦ The cursor is not on a delimiter ¦ O cursor não está sobre um delimitador
No se encontro pareja ¦ No matching delimiter found ¦ Nenhum par encontrado
Marcador quitado de la linea {#} ¦ Bookmark removed from line {#} ¦ Marcador removido da linha {#}
Marcador colocado en la linea {#} ¦ Bookmark set on line {#} ¦ Marcador colocado na linha {#}
No hay marcadores ¦ There are no bookmarks ¦ Não há marcadores
Marcador: linea {#} ¦ Bookmark: line {#} ¦ Marcador: linha {#}
Todo seleccionado ({#} lineas) ¦ Everything selected ({#} lines) ¦ Tudo selecionado ({#} linhas)
Seleccion copiada ¦ Selection copied ¦ Seleção copiada
Copiadas {#} lineas ¦ Copied {#} lines ¦ {#} linhas copiadas
Linea copiada ¦ Line copied ¦ Linha copiada
Seleccion cortada ¦ Selection cut ¦ Seleção recortada
Cortadas {#} lineas ¦ Cut {#} lines ¦ {#} linhas recortadas
Linea cortada ¦ Line cut ¦ Linha recortada
{} (portapapeles del sistema: {}) ¦ {} (system clipboard: {}) ¦ {} (área de transferência do sistema: {})
{} (copia interna lista; no se pudo acceder al portapapeles del sistema) ¦ {} (internal copy ready; the system clipboard could not be accessed) ¦ {} (cópia interna pronta; não foi possível acessar a área de transferência do sistema)
No se pudo leer el portapapeles del sistema (instala wl-clipboard, xclip o xsel) ¦ Could not read the system clipboard (install wl-clipboard, xclip or xsel) ¦ Não foi possível ler a área de transferência do sistema (instale wl-clipboard, xclip ou xsel)
Portapapeles del sistema importado ¦ System clipboard imported ¦ Área de transferência do sistema importada
Pegado ¦ Pasted ¦ Colado
Linea borrada ¦ Line deleted ¦ Linha excluída
{#} lineas borradas ¦ {#} lines deleted ¦ {#} linhas excluídas
Nada que indentar ¦ Nothing to indent ¦ Nada para indentar
Nada que desindentar ¦ Nothing to unindent ¦ Nada para desindentar
Linea indentado ¦ Line indented ¦ Linha indentada
Linea desindentado ¦ Line unindented ¦ Linha desindentada
Bloque indentado ¦ Block indented ¦ Bloco indentado
Bloque desindentado ¦ Block unindented ¦ Bloco desindentado
No hay espacios al final de las lineas ¦ There are no trailing spaces on any line ¦ Não há espaços no final das linhas
Espacios finales quitados en {#} linea ¦ Trailing spaces removed from {#} line ¦ Espaços finais removidos em {#} linha
Espacios finales quitados en {#} lineas ¦ Trailing spaces removed from {#} lines ¦ Espaços finais removidos em {#} linhas
Lineas: {#} | Palabras: {#} | Caracteres: {#} ¦ Lines: {#} | Words: {#} | Characters: {#} ¦ Linhas: {#} | Palavras: {#} | Caracteres: {#}
{} | Seleccion: {#} car. ¦ {} | Selection: {#} chars ¦ {} | Seleção: {#} car.
Bloque duplicado ¦ Block duplicated ¦ Bloco duplicado
Seleccion cancelada ¦ Selection cancelled ¦ Seleção cancelada
Seleccion iniciada: mueve el cursor para extenderla ¦ Selection started: move the cursor to extend it ¦ Seleção iniciada: mova o cursor para estendê-la
Modo solo lectura ¦ Read-only mode ¦ Modo somente leitura
Guias de indentacion desactivadas en este archivo ¦ Indent guides disabled in this file ¦ Guias de indentação desativadas neste arquivo
Guias de indentacion activadas en este archivo ¦ Indent guides enabled in this file ¦ Guias de indentação ativadas neste arquivo
Guias de sangria {} a mano en este archivo (la regla diria: {}) ¦ Indent guides {} manually in this file (the rule would say: {}) ¦ Guias de indentação {} manualmente neste arquivo (a regra diria: {})
Guias de sangria activadas: {} ¦ Indent guides enabled: {} ¦ Guias de indentação ativadas: {}
Guias de sangria desactivadas: {} ¦ Indent guides disabled: {} ¦ Guias de indentação desativadas: {}
activadas ¦ enabled ¦ ativadas
desactivadas ¦ disabled ¦ desativadas
documento sin nombre (guides_unnamed) ¦ unnamed document (guides_unnamed) ¦ documento sem nome (guides_unnamed)
texto corriente {} (lista interna) ¦ plain text {} (internal list) ¦ texto corrido {} (lista interna)
sin regla (guias por defecto) ¦ no rule (default guides) ¦ sem regra (guias padrão)
sin regla (indent_guides = no) ¦ no rule (indent_guides = no) ¦ sem regra (indent_guides = no)
Pantalla: {} (locale {}) ¦ Screen: {} (locale {}) ¦ Tela: {} (locale {})
Curses con UTF-8 ancho ¦ Curses with wide UTF-8 ¦ Curses com UTF-8 largo
Curses sin UTF-8 ancho: dibujo directo en la terminal ¦ Curses without wide UTF-8: direct drawing on the terminal ¦ Curses sem UTF-8 largo: desenho direto no terminal
Curses sin UTF-8 ancho: solo ASCII ¦ Curses without wide UTF-8: ASCII only ¦ Curses sem UTF-8 largo: somente ASCII
Hay cambios sin guardar (y en {#} pestana(s) mas). ¿Salir sin guardar? (s/N): ¦ There are unsaved changes (and in {#} more tab(s)). Quit without saving? (y/N): ¦ Há alterações não salvas (e em mais {#} aba(s)). Sair sem salvar? (s/N):
Hay cambios sin guardar. ¿Salir sin guardar? (s/N): ¦ There are unsaved changes. Quit without saving? (y/N): ¦ Há alterações não salvas. Sair sem salvar? (s/N):
No se puede abrir {}: {} ¦ Cannot open {}: {} ¦ Não é possível abrir {}: {}
Error: sin permiso para entrar en {} ¦ Error: no permission to enter {} ¦ Erro: sem permissão para entrar em {}
Ya estas en la raiz del sistema ¦ You are already at the system root ¦ Você já está na raiz do sistema
Error: sin permiso para abrir la carpeta {} ¦ Error: no permission to open the folder {} ¦ Erro: sem permissão para abrir a pasta {}
Ya esta abierto: {} ¦ Already open: {} ¦ Já está aberto: {}
Error: no es un archivo regular: {} ¦ Error: not a regular file: {} ¦ Erro: não é um arquivo regular: {}
Error: archivo demasiado grande ({} MB, maximo {#} MB): {} ¦ Error: file too large ({} MB, maximum {#} MB): {} ¦ Erro: arquivo grande demais ({} MB, máximo {#} MB): {}
Error: parece un archivo binario, no se abre: {} ¦ Error: it looks like a binary file, not opening: {} ¦ Erro: parece um arquivo binário, não será aberto: {}
{} pesa {} MB. ¿Abrir? (s/N): ¦ {} weighs {} MB. Open it? (y/N): ¦ {} pesa {} MB. Abrir? (s/N):
Apertura cancelada ¦ Opening cancelled ¦ Abertura cancelada
{} no es UTF-8 valido; al guardar se reemplazaran bytes. ¿Abrir? (s/N): ¦ {} is not valid UTF-8; bytes will be replaced when saving. Open it? (y/N): ¦ {} não é UTF-8 válido; ao salvar, bytes serão substituídos. Abrir? (s/N):
{#} coincidencia(s) ¦ {#} match(es) ¦ {#} correspondência(s)
Sin coincidencias ¦ No matches ¦ Sem correspondências
No hay resultado seleccionado ¦ No result selected ¦ Nenhum resultado selecionado
No hay archivo actual para ubicar ¦ There is no current file to locate ¦ Não há arquivo atual para localizar
Error: no se puede ubicar el archivo actual ¦ Error: cannot locate the current file ¦ Erro: não é possível localizar o arquivo atual
Archivo ubicado: {} ¦ File located: {} ¦ Arquivo localizado: {}
Error: el nombre no puede contener / ni caracteres de control ¦ Error: the name cannot contain / or control characters ¦ Erro: o nome não pode conter / nem caracteres de controle
Error: nombre no valido ¦ Error: invalid name ¦ Erro: nome inválido
Error: nombre demasiado largo (maximo 255 bytes) ¦ Error: name too long (maximum 255 bytes) ¦ Erro: nome longo demais (máximo 255 bytes)
Error: modo solo lectura, no se puede crear, renombrar ni borrar ¦ Error: read-only mode, cannot create, rename or delete ¦ Erro: modo somente leitura, não é possível criar, renomear nem excluir
Error: sal de la busqueda (Esc) para crear, renombrar o borrar ¦ Error: leave the search (Esc) to create, rename or delete ¦ Erro: saia da busca (Esc) para criar, renomear ou excluir
Nueva carpeta en {}: ¦ New folder in {}: ¦ Nova pasta em {}:
Nuevo archivo en {}: ¦ New file in {}: ¦ Novo arquivo em {}:
Error: ya existe {} ¦ Error: {} already exists ¦ Erro: {} já existe
Error: no se pudo crear la carpeta: {} ¦ Error: could not create the folder: {} ¦ Erro: não foi possível criar a pasta: {}
Error: no se pudo crear el archivo: {} ¦ Error: could not create the file: {} ¦ Erro: não foi possível criar o arquivo: {}
Carpeta creada: {} ¦ Folder created: {} ¦ Pasta criada: {}
Error: no hay nada seleccionado ¦ Error: nothing is selected ¦ Erro: nada está selecionado
Error: no se pudo renombrar: {} ¦ Error: could not rename: {} ¦ Erro: não foi possível renomear: {}
Renombrado a {} ¦ Renamed to {} ¦ Renomeado para {}
Error: esta abierto en el editor, no se borra: {} ¦ Error: it is open in the editor, not deleting: {} ¦ Erro: está aberto no editor, não será excluído: {}
Error: no se puede leer la carpeta: {} ¦ Error: cannot read the folder: {} ¦ Erro: não é possível ler a pasta: {}
Error: la carpeta no esta vacia (solo se borran carpetas vacias): {} ¦ Error: the folder is not empty (only empty folders are deleted): {} ¦ Erro: a pasta não está vazia (só se excluem pastas vazias): {}
la carpeta vacia ¦ the empty folder ¦ a pasta vazia
el enlace ¦ the link ¦ o link
el archivo ¦ the file ¦ o arquivo
¿Borrar {} "{}"? Es permanente. (s/N): ¦ Delete {} "{}"? This is permanent. (y/N): ¦ Excluir {} "{}"? É permanente. (s/N):
Borrado cancelado ¦ Deletion cancelled ¦ Exclusão cancelada
Error: no se pudo borrar: {} ¦ Error: could not delete: {} ¦ Erro: não foi possível excluir: {}
Eliminado: {} ¦ Deleted: {} ¦ Excluído: {}
Ruta copiada: {} ¦ Path copied: {} ¦ Caminho copiado: {}
Carpeta: {} ¦ Folder: {} ¦ Pasta: {}
Error: no existe {} ¦ Error: {} does not exist ¦ Erro: {} não existe
Ir a carpeta (ruta absoluta, relativa o ~): ¦ Go to folder (absolute or relative path, or ~): ¦ Ir para a pasta (caminho absoluto, relativo ou ~):
Orden: {} ¦ Order: {} ¦ Ordem: {}
por nombre ¦ by name ¦ por nome
por fecha (recientes primero) ¦ by date (newest first) ¦ por data (mais recentes primeiro)
por tamaño (mayores primero) ¦ by size (largest first) ¦ por tamanho (maiores primeiro)
Error: terminal muy estrecha para el panel (minimo 70 columnas) ¦ Error: terminal too narrow for the panel (minimum 70 columns) ¦ Erro: terminal estreito demais para o painel (mínimo 70 colunas)
Panel de archivos cerrado ¦ File panel closed ¦ Painel de arquivos fechado
Ancho del panel automatico ¦ Automatic panel width ¦ Largura automática do painel
Archivos ocultos activado ¦ Hidden files shown ¦ Arquivos ocultos mostrados
Archivos ocultos desactivado ¦ Hidden files hidden ¦ Arquivos ocultos escondidos
Panel actualizado ¦ Panel refreshed ¦ Painel atualizado
(vacía) ¦ (empty) ¦ (vazia)
... (+{#} más) ¦ ... (+{#} more) ¦ ... (+{#} mais)
(escribe para buscar) ¦ (type to search) ¦ (digite para buscar)
(sin resultados) ¦ (no results) ¦ (sem resultados)
... (+{#} más: afina la búsqueda) ¦ ... (+{#} more: refine the search) ¦ ... (+{#} mais: refine a busca)
... (índice parcial) ¦ ... (partial index) ¦ ... (índice parcial)
(escribe y pulsa Enter) ¦ (type and press Enter) ¦ (digite e pressione Enter)
... (búsqueda parcial) ¦ ... (partial search) ¦ ... (busca parcial)
Tab:nombre  Enter:buscar/abrir ¦ Tab:name  Enter:search/open ¦ Tab:nome  Enter:buscar/abrir
Tab:texto  Enter:abrir  Esc ¦ Tab:text  Enter:open  Esc ¦ Tab:texto  Enter:abrir  Esc
Esc: arbol  / nombre  f texto ¦ Esc: tree  / name  f text ¦ Esc: árvore  / nome  f texto
? ayuda  / buscar  a nuevo ¦ ? help  / search  a new ¦ ? ajuda  / buscar  a novo
Esc en el panel: arbol ¦ Esc in the panel: tree ¦ Esc no painel: árvore
nombre ¦ name ¦ nome
fecha ¦ date ¦ data
tamaño ¦ size ¦ tamanho
+ocultos ¦ +hidden ¦ +ocultos
F1 Ayuda | Ctrl+S Guardar | Ctrl+F Buscar | Ctrl+A Todo | Ctrl+C/X/U Copiar/Cortar/Pegar | Ctrl+Q Salir | {} Archivos ¦ F1 Help | Ctrl+S Save | Ctrl+F Search | Ctrl+A All | Ctrl+C/X/U Copy/Cut/Paste | Ctrl+Q Quit | {} Files ¦ F1 Ajuda | Ctrl+S Salvar | Ctrl+F Buscar | Ctrl+A Tudo | Ctrl+C/X/U Copiar/Recortar/Colar | Ctrl+Q Sair | {} Arquivos
Listo | mensajes:{#} ¦ Ready | messages:{#} ¦ Pronto | mensagens:{#}
AYUDA - Editor de texto en Perl ¦ HELP - Perl text editor ¦ AJUDA - Editor de texto em Perl
Flechas / Re Pag: desplazar | q o Esc: cerrar | {}-{} de {} ¦ Arrows / Page Up: scroll | q or Esc: close | {}-{} of {} ¦ Setas / Page Up: rolar | q ou Esc: fechar | {}-{} de {}
NOTAS ¦ NOTES ¦ NOTAS
Seleccione el idioma ¦ Choose the language ¦ Escolha o idioma
Flechas: mover | Enter: elegir | Esc: cancelar ¦ Arrows: move | Enter: choose | Esc: cancel ¦ Setas: mover | Enter: escolher | Esc: cancelar
Idioma cambiado a {} (guardado) ¦ Language changed to {} (saved) ¦ Idioma alterado para {} (salvo)
Idioma cambiado a {} (solo esta sesion: {}) ¦ Language changed to {} (this session only: {}) ¦ Idioma alterado para {} (somente nesta sessão: {})
Idioma: {} ({}) | disponibles: {} | language CODIGO, auto, list, template, reset ¦ Language: {} ({}) | available: {} | language CODE, auto, list, template, reset ¦ Idioma: {} ({}) | disponíveis: {} | language CÓDIGO, auto, list, template, reset
Idioma desconocido: {} (language list) ¦ Unknown language: {} (language list) ¦ Idioma desconhecido: {} (language list)
Idiomas: {} ¦ Languages: {} ¦ Idiomas: {}
Preferencias guardadas restablecidas (idioma: {}) ¦ Saved preferences reset (language: {}) ¦ Preferências salvas redefinidas (idioma: {})
No hay preferencias guardadas que restablecer ¦ There are no saved preferences to reset ¦ Não há preferências salvas para redefinir
Se borraran solo las preferencias guardadas por el editor (idioma); la configuracion y lo demas no se tocan. ¿Continuar? (s/N): ¦ Only the preferences saved by the editor (language) will be deleted; the configuration and everything else are untouched. Continue? (y/N): ¦ Somente as preferências salvas pelo editor (idioma) serão excluídas; a configuração e o resto não são alterados. Continuar? (s/N):
Restablecimiento cancelado ¦ Reset cancelled ¦ Redefinição cancelada
Plantilla de idioma creada: {} ¦ Language template created: {} ¦ Modelo de idioma criado: {}
Error al crear la plantilla de idioma: {} ¦ Error creating the language template: {} ¦ Erro ao criar o modelo de idioma: {}
Uso: language template CODIGO [Nombre] ¦ Usage: language template CODE [Name] ¦ Uso: language template CÓDIGO [Nome]
Archivo de preferencias: {} ¦ Preferences file: {} ¦ Arquivo de preferências: {}
F5 language ¦ F5 language ¦ F5 language
Cambiar el idioma de la interfaz (menu); language en|es|pt|auto|list ¦ Change the interface language (menu); language en|es|pt|auto|list ¦ Mudar o idioma da interface (menu); language en|es|pt|auto|list
F5 reset ¦ F5 reset ¦ F5 reset
Borrar las preferencias guardadas (idioma) y volver a los valores de fabrica ¦ Delete the saved preferences (language) and return to the factory values ¦ Apagar as preferências salvas (idioma) e voltar aos valores de fábrica
IDIOMA ¦ LANGUAGE ¦ IDIOMA
Se guarda en el archivo prefs junto a la configuracion ¦ Saved in the prefs file next to the configuration ¦ Salvo no arquivo prefs ao lado da configuração
language = es|en|pt|auto ¦ language = es|en|pt|auto ¦ language = es|en|pt|auto
Idioma inicial (la preferencia guardada con F5 language tiene prioridad) ¦ Initial language (the preference saved with F5 language takes priority) ¦ Idioma inicial (a preferência salva com F5 language tem prioridade)
--lang CODIGO ¦ --lang CODE ¦ --lang CÓDIGO
Idioma solo para esta sesion (no se guarda) ¦ Language for this session only (not saved) ¦ Idioma somente para esta sessão (não é salvo)
Persistencia ¦ Persistence ¦ Persistência
Activado por configuracion ¦ Enabled by configuration ¦ Ativado por configuração
Desactivado (usa scroll horizontal) ¦ Disabled (uses horizontal scroll) ¦ Desativado (usa rolagem horizontal)
tab RUTA ¦ tab PATH ¦ tab CAMINHO
insert RUTA ¦ insert PATH ¦ insert CAMINHO
save-as RUTA ¦ save-as PATH ¦ save-as CAMINHO
No se puede cerrar {}: {} ¦ Cannot close {}: {} ¦ Não é possível fechar {}: {}
Ir a linea: ¦ Go to line: ¦ Ir para a linha:
Definicion: ¦ Definition: ¦ Definição:
Comando (save, undo, redo, goto, theme, pantalla): ¦ Command (save, undo, redo, goto, theme, screen): ¦ Comando (save, undo, redo, goto, theme, screen):
(buscando...) ¦ (searching...) ¦ (buscando...)
Buscar (Tab: nombre/contenido, Enter: abrir, Esc: salir): ¦ Search (Tab: name/content, Enter: open, Esc: leave): ¦ Buscar (Tab: nome/conteúdo, Enter: abrir, Esc: sair):
Linea comentado/descomentado ({}) ¦ Line commented/uncommented ({}) ¦ Linha comentada/descomentada ({})
Bloque comentado/descomentado ({}) ¦ Block commented/uncommented ({}) ¦ Bloco comentado/descomentado ({})
END_LANG_DATA


$ENV{ESCDELAY} = 25;

# Editor tipo Nano hecho en Perl con ncurses
#
# Requisitos: Curses y Text::CharWidth (Ubuntu: libcurses-perl
# libtext-charwidth-perl; CPAN: Curses Text::CharWidth).
#
# NOTA sobre el modo de terminal: se usa raw() en vez de cbreak() para
# que Ctrl+S/Ctrl+Q no disparen el control de flujo XON/XOFF de la
# terminal y Ctrl+Z no suspenda el proceso (ver setup_terminal). Como
# consecuencia Ctrl+C ya no mata el programa y se puede usar para
# "copiar" con seguridad.
#
# Atajos (F1 abre la ayuda completa dentro del editor):
#   ARCHIVO    Ctrl+S Guardar | Ctrl+G Guardar como | Ctrl+Q Salir
#   MOVERSE    Ctrl+T Inicio de archivo | Ctrl+E Final de archivo | Ctrl+L Ir a linea
#   BUSCAR     Ctrl+F Buscar | F3 Siguiente | F4 Anterior | Ctrl+R Reemplazar
#   SELECCION  Ctrl+A Todo | Ctrl+6 o F8 Marcar | Esc Cancelar
#              Ctrl+C Copiar | Ctrl+X Cortar | Ctrl+U Pegar
#   EDICION    Ctrl+Z Deshacer | Ctrl+Y Rehacer | Ctrl+D Duplicar
#              Ctrl+K Borrar linea/bloque | Ctrl+P / Ctrl+O Mover linea/bloque
#              Tab / Shift+Tab Indentar / desindentar | Ctrl+/ Comentar
#              F2 Quitar espacios al final
#   VISTA      Ctrl+N Numeros de linea | Ctrl+B Guias (archivo actual) | Ctrl+W Estadisticas
#   RECUP     EDIT_RECOVERY_DIR o --recovery-dir DIR para cambiar la ruta
#
# Guias de sangria: no se dibujan en texto corriente (.txt, .log, .md, README,
# LICENSE, COPYING...). El archivo de configuracion (~/.config/perl-editor/config,
# EDIT_CONFIG o --config) permite cambiarlo:
#   guides_off = .conf, NOTAS, *.cfg   tipos que NO llevan guias (las lineas se suman)
#   guides_on = .md, Makefile          tipos que SI llevan guias (ganan a guides_off)
#   guides_defaults = no               ignora la lista interna de texto corriente
#   guides_unnamed = yes               guias tambien en el documento sin nombre
#   indent_guides = no                 sin guias salvo guides_on o Ctrl+B
# Panel de archivos: panel_show_hidden = yes (arranca mostrando ocultos), search_hidden =
# yes|no|follow (la busqueda incluye ocultos) y open_in_tabs = yes|no (no: cada archivo
# abierto reutiliza la pestana actual si no tiene cambios sin guardar).
# En F5 el comando "guides" muestra la regla aplicada (guides on|off|auto cambia a mano).
#
# Con una seleccion activa, escribir un caracter, Enter, Tab, Supr o
# Backspace reemplaza/borra la seleccion primero (como en cualquier
# editor comun), en vez de dejarla ahi ignorada.

my $recovery_dir = $ENV{EDIT_RECOVERY_DIR};
my $readonly = 0;
my $soft_wrap = 0;
my $indent_width = 4;
my $show_indent_guides = 1;     # config: indent_guides = yes|no (valor para los tipos de archivo sin regla)
my @guides_off;                 # config: guides_off = lista de tipos sin guias (varias lineas se suman)
my @guides_on;                  # config: guides_on = lista de tipos con guias (gana a todo lo demas)
my $guides_defaults = 1;        # config: guides_defaults = yes|no (lista interna de texto corriente)
my $guides_unnamed = 0;         # config: guides_unnamed = yes|no (documento sin nombre)
my %guides_override;            # archivo => 1/0 puesto a mano (Ctrl+B o "guides on|off")
my $open_in_tabs = 1;           # config: open_in_tabs = yes|no (cada archivo abierto desde el panel va a su pestana)
my $panel_hidden_start = 0;     # config: panel_show_hidden = yes (el panel arranca mostrando archivos ocultos)
my $panel_search_hidden = 'yes';# config: search_hidden = yes|no|follow (la busqueda incluye archivos ocultos)
my $autosave_interval = 3;
my $panel_key = "\cV";          # tecla del panel de archivos (config: panel_key = ctrl+LETRA)
my $panel_key_name = 'Ctrl+V';
my $panel_start_open = 0;       # config: panel_open = yes
my $panel_unicode = 'auto';     # config: panel_unicode = auto|yes|no (simbolos Unicode en pantalla)
my $panel_overlay = 'auto';     # config: panel_overlay = auto|yes|no (dibujo directo en la terminal)
my $config_file = $ENV{EDIT_CONFIG};
my $recent_file;
if (!defined($recovery_dir) || $recovery_dir eq '') {
    my $state_home = $ENV{XDG_STATE_HOME};
    $state_home = File::Spec->catdir($ENV{HOME}, '.local', 'state')
        unless defined($state_home) && length($state_home);
    $recovery_dir = File::Spec->catdir($state_home, 'perl-editor', 'recovery');
}
# Las opciones pueden ir en cualquier orden, siempre antes del nombre del archivo.
my ($syn_dump, $syn_force, $syn_list, $i18n_force) = (0, undef, 0, undef);
while (@ARGV && $ARGV[0] =~ /^--(?:recovery-dir|readonly|config|highlight|syntax|list-syntax|lang)$/) {
    my $option = shift @ARGV;
    if ($option eq '--recovery-dir') {
        $recovery_dir = shift @ARGV
            or die "Uso: $0 [--recovery-dir DIRECTORIO] ARCHIVO\n";
    } elsif ($option eq '--readonly') {
        $readonly = 1;
    } elsif ($option eq '--highlight') {
        $syn_dump = 1;
    } elsif ($option eq '--list-syntax') {
        $syn_list = 1;
    } elsif ($option eq '--lang') {
        $i18n_force = shift @ARGV
            or die "Uso: $0 [--lang CODIGO] ARCHIVO\n";
    } elsif ($option eq '--syntax') {
        $syn_force = shift @ARGV
            or die "Uso: $0 [--syntax LENGUAJE] ARCHIVO\n";
    } else {
        $config_file = shift @ARGV
            or die "Uso: $0 [--config ARCHIVO] ARCHIVO\n";
    }
}
$recovery_dir = File::Spec->rel2abs($recovery_dir)
    unless File::Spec->file_name_is_absolute($recovery_dir);
my $filename = shift @ARGV || "";
unless (defined $config_file && length $config_file) {
    my $cfg_home = $ENV{XDG_CONFIG_HOME} || File::Spec->catdir($ENV{HOME}, '.config');
    $config_file = File::Spec->catfile($cfg_home, 'perl-editor', 'config');
}
sub load_config {
    return unless -f $config_file;
    open my $fh, '<:raw', $config_file or return;
    while (my $line = <$fh>) {
        chomp $line;
        next if $line =~ /^\s*(?:#|$)/;
        my ($key, $value) = $line =~ /^\s*([A-Za-z_][A-Za-z0-9_.]*)\s*=\s*(.*?)\s*$/;
        next unless defined $key;
        $value =~ s/\s+#.*$//;                 # comentario al final de la linea: "clave = valor   # nota"
        next if Syn::config($key, $value);      # opciones del resaltado de sintaxis
        $indent_width = int($value) if $key eq 'tab_width' && $value =~ /^\d+$/ && $value > 0;
        $autosave_interval = 0 + $value if $key eq 'autosave_seconds' && $value =~ /^\d+(?:\.\d+)?$/;
        $soft_wrap = ($value =~ /^(?:1|yes|true|on)$/i) if $key eq 'soft_wrap';
        $readonly = ($value =~ /^(?:1|yes|true|on)$/i) if $key eq 'readonly';
        $panel_start_open = ($value =~ /^(?:1|yes|true|on)$/i) if $key eq 'panel_open';
        $show_indent_guides = ($value =~ /^(?:1|yes|true|on|si)$/i) if $key eq 'indent_guides';
        $guides_defaults = ($value =~ /^(?:1|yes|true|on|si)$/i) if $key eq 'guides_defaults';
        $guides_unnamed = ($value =~ /^(?:1|yes|true|on|si)$/i) if $key eq 'guides_unnamed';
        push @guides_off, grep { length } split(/[\s,;]+/, $value) if $key eq 'guides_off';
        push @guides_on,  grep { length } split(/[\s,;]+/, $value) if $key eq 'guides_on';
        $open_in_tabs = ($value =~ /^(?:1|yes|true|on|si)$/i) if $key eq 'open_in_tabs';
        $panel_hidden_start = ($value =~ /^(?:1|yes|true|on|si)$/i) if $key eq 'panel_show_hidden';
        $panel_search_hidden = lc($value) if $key eq 'search_hidden' && $value =~ /^(?:yes|no|follow)$/i;
        $panel_unicode = lc($value) if $key eq 'panel_unicode' && $value =~ /^(?:auto|yes|no)$/i;
        $panel_overlay = lc($value) if $key eq 'panel_overlay' && $value =~ /^(?:auto|yes|no)$/i;
        if ($key eq 'panel_key' && $value =~ /^ctrl\+([a-z])$/i) {
            my $letter = uc $1;
            # I, J, M y H llegan como Tab, Enter y Retroceso: no se pueden usar.
            unless ($letter =~ /^[IJMH]$/) {
                $panel_key = chr(ord($letter) - 64);
                $panel_key_name = "Ctrl+$letter";
            }
        }
    }
    close $fh;
}
load_config();
{   # idioma: --lang > preferencia guardada > language= de la configuracion > espanol
    my $cfg_dir = File::Basename::dirname($config_file);
    $I18n::PREFS_PATH = File::Spec->catfile($cfg_dir, 'prefs');
    $I18n::LANG_DIR   = File::Spec->catdir($cfg_dir, 'lang');
    I18n::load_dir($I18n::LANG_DIR);
    my %prefs = I18n::prefs_read();
    my $code = (defined $i18n_force ? I18n::resolve($i18n_force) : undef)
            || I18n::resolve($prefs{language})
            || I18n::resolve($I18n::CONFIG_LANG)
            || $I18n::DEFAULT;
    I18n::set_language($code);
}
my $recent_home = $ENV{XDG_STATE_HOME} || File::Spec->catdir($ENV{HOME}, '.local', 'state');
$recent_file = File::Spec->catfile($recent_home, 'perl-editor', 'recent');
my @lines = ();
my @input_queue;
my $bracketed_paste = 0;
my $paste_payload = '';

sub load_file {
    my ($fn) = @_;
    return ("") unless $fn && -f $fn;
    open my $fh, '<:raw', $fn or die "No se puede abrir $fn: $!";
    local $/;
    my $raw = <$fh>;
    close $fh or die "No se puede cerrar $fn: $!";
    my $text = decode('UTF-8', $raw // '', FB_DEFAULT);
    $text =~ s/\r\n?/\n/g;
    my @out = split /\n/, $text, -1;
    @out = ("") unless @out;
    return @out;
}

@lines = load_file($filename);
if ($syn_list) { print join("\n", Syn::Lang::names()), "\n"; exit 0; }
if (defined $syn_force) {
    Syn::Lang::get(lc $syn_force) or die "Lenguaje de sintaxis desconocido: $syn_force (use --list-syntax)\n";
    $Syn::OVERRIDE{$filename // ''} = lc $syn_force;
}
if ($syn_dump) {      # --highlight: imprime el archivo coloreado con ANSI y sale
    binmode STDOUT, ':utf8';
    Syn::Theme::set_depth(($ENV{COLORTERM} || ($ENV{TERM} // '') =~ /256/) ? 256 : 16);
    my $hl_prof = Syn::profile_for($filename, $lines[0]);
    my $hl_doc  = Syn::Doc::for_file($filename // '', $hl_prof);
    Syn::Doc::ensure($hl_doc, \@lines, 0, $#lines);
    for my $i (0 .. $#lines) {
        print Syn::Render::ansi_line($lines[$i], Syn::Doc::runs_for($hl_doc, \@lines, $i)), "\n";
    }
    exit 0;
}
sub record_recent {
    return unless $filename;
    my $dir = File::Basename::dirname($recent_file);
    eval { make_path($dir, { mode => 0700 }) unless -d $dir; };
    my @old;
    if (open my $in, '<:raw', $recent_file) {
        @old = <$in>; close $in;
    }
    chomp @old;
    @old = ($filename, grep { $_ ne $filename } @old);
    splice @old, 20 if @old > 20;
    if (open my $out, '>:raw', $recent_file) {
        print {$out} "$_\n" for @old;
        close $out;
    }
}
record_recent();

sub setup_terminal {
    raw();      # en vez de cbreak(): desactiva ISIG/IXON (ver nota arriba)
    noecho();
    keypad(1);
    # La terminal envuelve los pegados (incluido el click central) entre
    # ESC[200~ y ESC[201~. Así podemos distinguirlos de Enter y no aplicar
    # la autoindentación carácter por carácter.
    $bracketed_paste = 1;
    print STDOUT "\e[?2004h";
    select STDOUT; $| = 1;
}

# ncurses (y la medida de ancho de los caracteres) necesitan una categoria
# LC_CTYPE UTF-8 ANTES de iniciar la pantalla; con un locale "C" o uno que no
# esta generado, hasta una libncursesw dibuja mal los caracteres de varios bytes.
# Se usa la del entorno y, si no es UTF-8, se prueban las habituales.
{
    my $found;
    for my $loc ("", "C.UTF-8", "C.utf8", "en_US.UTF-8", "en_US.utf8",
                 "es_EC.UTF-8", "es_EC.utf8", "es_ES.UTF-8", "es_ES.utf8") {
        my $r = eval { POSIX::setlocale(POSIX::LC_CTYPE(), $loc) };
        if (defined($r) && $r =~ /UTF-?8/i) { $found = 1; last; }
    }
    eval { POSIX::setlocale(POSIX::LC_CTYPE(), "") } unless $found;
}
initscr();
setup_terminal();

my ($max_y, $max_x);
getmaxyx($max_y, $max_x);
$max_y ||= 24;
$max_x ||= 80;

sub update_dimensions {
    getmaxyx($max_y, $max_x);
    $max_y = 3 if !$max_y || $max_y < 3;
    $max_x = 10 if !$max_x || $max_x < 10;
    invalidate_layout();
    panel_clamp();
    eval { clear() };       # repintado completo: evita restos de la pantalla anterior
}

my $cur_y = 0;
my $cur_x = 0;
my $scroll = 0;
my $hscroll = 0;
my $dirty = 0;
my $status_msg = "";
my @status_history;
my $status_sequence = 0;
my $last_status_rendered = "";
my $last_autosave = 0;
my $recovery_loaded = 0;
my $search_term = "";
my $search_regex;
my $search_is_regex = 0;
my %bookmarks;
my @completion_candidates;
my $completion_prefix = '';
my $completion_start = -1;
my $completion_length = 0;
my $completion_index = -1;
my @tabs;
my $tab_index = 0;
my $show_line_numbers = 1;
my $guide_char = "|";          # usa "\x{2502}" si tu terminal tiene UTF-8
my $indent_colors_enabled = 0;
my @indent_color_pairs;
my @indent_color_fg;       # color base de cada nivel de guia (para la linea actual)
my %folded_blocks;
my @display_rows;
my $layout_dirty = 1;
my %display_index_by_row;
my %visual_width_cache;
my %expanded_line_cache;
my %visual_columns_cache;
my @undo_stack = ();
my @redo_stack = ();
my $undo_bytes = 0;
my $selecting = 0;

# --- Estado del panel de archivos ---
my $panel_open = 0;             # panel visible
my $panel_focus = 0;            # las teclas van al panel
my $panel_root = '';            # carpeta raiz (ruta absoluta)
my @panel_nodes;                # filas visibles: { path name depth kind expanded }
my %panel_expanded;             # ruta => 1 para carpetas desplegadas
my $panel_sel = 0;
my $panel_scroll = 0;
my $panel_show_hidden = $panel_hidden_start;
my $panel_cursor_prev;          # visibilidad del cursor antes de entrar al panel
my $x_off = 0;                  # desplazamiento horizontal de caddstr (texto junto al panel)
my $PANEL_MAX_ENTRIES = 5000;   # por carpeta
my $PANEL_MAX_ROWS = 20000;     # filas totales del arbol
my $PANEL_CONFIRM_BYTES = 5 * 1024 * 1024;
my $PANEL_MAX_BYTES = 100 * 1024 * 1024;
my $PANEL_SEARCH_MAX = 500;     # resultados maximos de una busqueda
my $PANEL_SEARCH_VISIT = 40000; # entradas maximas que recorre una busqueda
my $panel_width_pref = 0;       # ancho elegido con < > (0 = automatico)
my $panel_sort = 'name';        # name | date | size
my $panel_mode = 'tree';        # tree | search
my $panel_query = '';           # ultima busqueda
my @panel_index;                # entradas de la busqueda (el disco se recorre una vez por busqueda)
my $panel_index_key = '';       # raiz y opcion de ocultos con que se construyo el indice
my $panel_index_partial = 0;    # el indice se corto por el limite de entradas
my @panel_tokens;               # palabras de la consulta actual (para resaltar)
my $panel_search_kind = 'name'; # name | text
my $panel_text_done = '';       # consulta para la que hay resultados de texto
my $panel_search_active = 0;    # se esta escribiendo la consulta
my $PANEL_TEXT_SECONDS = 2.5;   # limites de la busqueda en el contenido
my $PANEL_TEXT_MAX_FILE = 1_000_000;
my $PANEL_TEXT_MAX_FILES = 4000;
my $PANEL_TEXT_MAX_BYTES = 40_000_000;
my $PANEL_TEXT_PER_FILE = 20;

sub remember_status {
    return unless defined($status_msg) && length($status_msg);
    return if $status_msg eq $last_status_rendered;
    push @status_history, $status_msg;
    shift @status_history while @status_history > 12;
    $status_sequence++;
    $last_status_rendered = $status_msg;
}

sub status_kind {
    my ($msg) = @_;
    return 'ERROR' if $msg =~ /error|invalida|no se encontro|no encontrado|no hay|no existe|bloqueado|desconocido|no reconocido/i;
    return 'OK' if $msg =~ /guardado|pegado|copiad|cortad|encontrad|activado|desactivado|desplegado|plegado|reh[eí]cho|deshecho|exportado|insertado|recargado|duplicad|unidas|reformateado/i;
    return 'INFO';
}

sub invalidate_layout {
    $layout_dirty = 1;
    %display_index_by_row = ();
    %visual_width_cache = ();
    %expanded_line_cache = ();
    %visual_columns_cache = ();
}

sub save_tab_state {
    $tabs[$tab_index] = {
        filename => $filename, lines => [@lines], cur_y => $cur_y, cur_x => $cur_x,
        dirty => $dirty, bookmarks => {%bookmarks}, folded => {%folded_blocks},
        undo => [@undo_stack], redo => [@redo_stack], undo_bytes => $undo_bytes,
    };
}

# Restaura el estado guardado de una pestana (incluido su historial de deshacer).
sub restore_tab_state {
    my ($tab) = @_;
    $filename = $tab->{filename}; @lines = @{ $tab->{lines} };
    ($cur_y, $cur_x, $dirty) = @{$tab}{qw(cur_y cur_x dirty)};
    %bookmarks = %{ $tab->{bookmarks} }; %folded_blocks = %{ $tab->{folded} };
    @undo_stack = @{ $tab->{undo} || [] };
    @redo_stack = @{ $tab->{redo} || [] };
    $undo_bytes = $tab->{undo_bytes} || 0;
    $selecting = 0;
    ($scroll, $hscroll) = (0, 0);
    invalidate_layout(); refresh_display_rows(); ensure_visible();
}

# Abre un archivo en una pestana nueva. Devuelve 1 si se abrio y 0 si fallo.
# El archivo se carga ANTES de tocar el estado actual: si la lectura falla
# (permisos, etc.) el editor queda exactamente como estaba.
sub open_tab {
    my ($path, $replace) = @_;      # $replace: reutilizar la pestana actual (solo si no tiene cambios)
    return 0 unless $path;
    my @new_lines = eval { load_file($path) };
    if ($@) {
        (my $err = $@) =~ s/ at \S+ line \d+\.?\s*$//;
        $err =~ s/\s+$//;
        $status_msg = "Error al abrir: $err";
        return 0;
    }
    if ($replace && !$dirty) {
        remove_recovery();          # el respaldo del archivo anterior ya no hace falta
        $filename = $path; @lines = @new_lines;
        ($cur_y, $cur_x, $scroll, $hscroll) = (0, 0, 0, 0);
        %bookmarks = (); %folded_blocks = ();
        @undo_stack = (); @redo_stack = (); $undo_bytes = 0; $selecting = 0;
        record_recent(); invalidate_layout(); refresh_display_rows();
        $status_msg = "Archivo abierto: $filename";
        return 1;
    }
    save_tab_state();
    $filename = $path; @lines = @new_lines;
    ($cur_y, $cur_x, $scroll, $hscroll) = (0, 0, 0, 0);
    $dirty = 0; %bookmarks = (); %folded_blocks = ();
    @undo_stack = (); @redo_stack = (); $undo_bytes = 0; $selecting = 0;
    $tab_index = scalar(@tabs);
    $tabs[$tab_index] = undef;
    record_recent(); invalidate_layout(); refresh_display_rows();
    $status_msg = "Pestana abierta: $filename";
    return 1;
}

sub next_tab {
    return $status_msg = "No hay otras pestanas" unless @tabs;
    save_tab_state();
    $tab_index = ($tab_index + 1) % scalar(@tabs);
    my $tab = $tabs[$tab_index];
    return unless $tab;
    restore_tab_state($tab);
    $status_msg = "Pestana: " . ($filename || '[Sin nombre]');
}

# Cambia a una pestana concreta (la usa el panel de archivos).
sub goto_tab {
    my ($idx) = @_;
    return unless defined($idx) && $idx >= 0 && $idx <= $#tabs && $idx != $tab_index;
    my $tab = $tabs[$idx] or return;
    save_tab_state();
    $tab_index = $idx;
    restore_tab_state($tab);
    $status_msg = "Pestana: " . ($filename || '[Sin nombre]');
}

sub setup_indent_colors {
    return unless eval { has_colors() };
    my $ok = eval {
        start_color();
        use_default_colors();
        my @colors = (COLOR_CYAN, COLOR_YELLOW, COLOR_GREEN,
                      COLOR_MAGENTA, COLOR_BLUE, COLOR_RED);
        @indent_color_pairs = ();
        @indent_color_fg = @colors;
        for my $i (0 .. $#colors) {
            my $pair = 20 + $i;
            init_pair($pair, $colors[$i], -1);
            push @indent_color_pairs, $pair;
        }
        1;
    };
    $indent_colors_enabled = $ok ? 1 : 0;
}

setup_indent_colors();
Syn::Render::init_curses();       # profundidad de color y atributos del resaltado

# Algunas versiones de Curses (compiladas contra ncurses SIN soporte de
# caracteres anchos) no dibujan bien los caracteres UTF-8 de varios bytes: los
# bytes 0x80-0x9F salen como "~T", "~B"..., y cada caracter ocupa varias celdas,
# lo que desalinea las filas y deja restos al redimensionar. Se detecta al
# arrancar y, si hace falta, se usan simbolos ASCII (config: panel_unicode).
sub probe_curses_wide {
    my $ok = eval {
        erase();
        move(0, 0);
        addstr(0, 0, "\xE2\x94\x82");        # U+2502 codificado en UTF-8
        move(0, 1);
        my $cell = inch();
        erase();
        (($cell & 0xFF) == 0x20) ? 1 : 0;     # con soporte ancho, la celda siguiente queda vacia
    };
    return $ok ? 1 : 0;
}
my $curses_wide = $panel_unicode eq 'yes' ? 1
                : $panel_unicode eq 'no'  ? 0
                : probe_curses_wide();

# Si Curses no dibuja bien UTF-8, el panel y las filas inferiores con texto no
# ASCII se pintan directamente en la terminal justo despues de refresh()
# (ver overlay_flush). Asi los nombres salen tal cual (ñ, emojis, japones...).
# panel_overlay = no los deja en ASCII sin tildes.
my $panel_raw = $panel_unicode eq 'no'   ? 0
              : $panel_overlay eq 'yes'  ? 1
              : $panel_overlay eq 'no'   ? 0
              : ($curses_wide ? 0 : 1);

my %PG = ($curses_wide || $panel_raw) ? (
    sep => "\x{2502}", thumb => "\x{2503}", open => "\x{25BC}", closed => "\x{25B6}",
    mid => "\x{251C} ", last => "\x{2514} ", vert => "\x{2502} ",
    bullet => "\x{2022}", ell => "\x{2026}",
) : (
    sep => '|', thumb => '#', open => 'v', closed => '>',
    mid => '|-', last => '`-', vert => '| ',
    bullet => '*', ell => '~',
);

# Marcadores de plegado del editor: los dibuja Curses, asi que dependen solo de
# que Curses admita UTF-8 (no del dibujo directo).
my %EG = $curses_wide
    ? (closed => "\x{25B6}", open => "\x{25BC}", bookmark => "\x{25C6}")
    : (closed => '>',        open => 'v',        bookmark => '*');

# Trozos a pintar directamente en la terminal tras refresh(): [y, x, texto, banderas, color].
# Banderas: 1 = inverso, 2 = negrita, 4 = tenue.
my @overlay;
my @OVERLAY_FG = (36, 33, 32, 35, 34, 31);  # mismo orden que la paleta: cian, amarillo, verde, magenta, azul, rojo

# Version solo-ASCII de un texto (sin tildes; lo demas pasa a "?") para
# mostrarlo en una pantalla que no admite UTF-8 de varios bytes.
sub panel_ascii {
    my ($s) = @_;
    my $d = NFD($s);
    $d =~ s/\p{M}+//g;
    $d =~ s/[^\x20-\x7E]/?/g;
    return $d;
}

# Texto listo para dibujar: tal cual si la pantalla admite UTF-8 (nativo o por
# dibujo directo); sin tildes si no.
sub panel_show {
    my ($s) = @_;
    return ($curses_wide || $panel_raw) ? $s : panel_ascii($s);
}

# Envia a la terminal los trozos acumulados, con posicionamiento absoluto, y
# deja el cursor y los atributos como estaban.
sub overlay_flush {
    return unless @overlay;
    my $buf = "\e7";                                    # guardar cursor y atributos
    for my $s (@overlay) {
        my ($y, $x, $text, $flags, $color) = @$s;
        next unless defined($text) && length($text);
        $text =~ s/\p{Cc}/?/g;                          # nunca enviar controles (ESC...) a la terminal
        my @codes = (0);
        push @codes, 7 if $flags & 1;
        push @codes, 1 if $flags & 2;
        push @codes, 2 if $flags & 4;
        push @codes, $OVERLAY_FG[$color]
            if defined($color) && $indent_colors_enabled && defined $OVERLAY_FG[$color];
        $buf .= sprintf("\e[%d;%dH\e[%sm", $y + 1, $x + 1, join(';', @codes)) . encode('UTF-8', $text);
    }
    $buf .= "\e[0m\e8";                                 # restaurar atributos y cursor
    @overlay = ();
    my $off = 0;
    while ($off < length $buf) {
        my $n = syswrite(STDOUT, $buf, length($buf) - $off, $off);
        last unless defined $n && $n > 0;
        $off += $n;
    }
}

# Los nombres de archivo del editor son bytes UTF-8; para medirlos y enviarlos
# en bruto hay que convertirlos a caracteres (si no, se codificarian dos veces).
sub raw_chars {
    my ($t) = @_;
    return $t if !defined($t) || utf8::is_utf8($t);
    my $d = $t;
    return utf8::decode($d) ? $d : $t;
}

# Dibuja una fila completa con un solo estilo (banderas como en @overlay). Con
# dibujo directo, la fila con texto no ASCII se pinta en bruto y a Curses se le
# deja una fila de espacios del mismo estilo MAS subrayado. Ese atributo no se
# usa en ningun otro sitio: cuando la fila vuelve al dibujo normal, Curses ve
# el atributo distinto y reenvia toda la fila, asi que no pueden quedar restos
# del texto pintado en bruto (aunque las celdas nuevas sean espacios).
sub row_put {
    my ($y, $text, $flags) = @_;
    $flags ||= 0;
    my $attr = (($flags & 1) ? A_REVERSE : 0) | (($flags & 2) ? A_BOLD : 0) | (($flags & 4) ? A_DIM : 0);
    if ($panel_raw && $text =~ /[^\x00-\x7F]/) {
        $text = raw_chars($text);
        my $placeholder = $attr | A_UNDERLINE;
        attron($placeholder);
        caddstr($y, 0, ' ' x visual_width($text));
        attroff($placeholder);
        push @overlay, [$y, 0, $text, $flags];
        return;
    }
    attron($attr) if $attr;
    caddstr($y, 0, $text);
    attroff($attr) if $attr;
}

# Ajusta un texto al ancho de una fila (en columnas de pantalla, no en caracteres).
sub row_fit {
    my ($text) = @_;
    $text = raw_chars($text);
    my $w = $max_x - 1;
    $w = 1 if $w < 1;
    my $t = visual_slice($text . (' ' x $max_x), 0, $w);
    my $tw = visual_width($t);
    $t .= ' ' x ($w - $tw) if $tw < $w;
    return $t;
}

sub code_braces {
    my ($line) = @_;
    my ($ext) = $filename =~ /\.([^.\/]+)$/;
    $ext = lc($ext // '');
    my $out = '';
    my ($quote, $escape) = ('', 0);
    for (my $i = 0; $i < length($line); $i++) {
        my $c = substr($line, $i, 1);
        my $n = substr($line, $i, 2);
        if ($quote) {
            if ($escape) { $escape = 0; next; }
            if ($c eq '\\') { $escape = 1; next; }
            $quote = '' if $c eq $quote;
            next;
        }
        if ($c eq '"' || $c eq "'") { $quote = $c; next; }
        last if $c eq '#' && $ext !~ /^(?:c|cpp|java|js|ts|go|rs)$/;
        last if ($n eq '//' || ($n eq '--' && $ext =~ /^(?:sql|hs|ada)$/));
        $out .= $c;
    }
    return $out;
}

sub indentation_language {
    my ($ext) = $filename =~ /\.([^.\/]+)$/;
    $ext = lc($ext // '');
    return $ext =~ /^(?:py|pyw|yaml|yml|sh|bash|zsh|fish|rb|lua|awk|nim|r|jl|tcl|ps1|coffee|mk|make|json)$/;
}

sub leading_indent_width {
    my ($line) = @_;
    return 0 unless $line =~ /^(\s*)/;
    return visual_width($1);
}

sub indentation_ranges {
    return () unless indentation_language();
    my %ranges;
    my @indent = map { $_ =~ /\S/ ? leading_indent_width($_) : undef } @lines;
    my @open;
    for my $i (0 .. $#lines) {
        next unless defined $indent[$i];
        while (@open && $indent[$i] <= $open[-1][1]) {
            my ($start, undef) = @{ pop @open };
            my $end = $i - 1;
            $ranges{$start} = $end if $end > $start;
        }
        my $next = $i + 1;
        $next++ while $next <= $#lines && !defined($indent[$next]);
        if ($next <= $#lines && $indent[$next] > $indent[$i]) {
            push @open, [$i, $indent[$i]];
        }
    }
    while (@open) {
        my ($start, undef) = @{ pop @open };
        $ranges{$start} = $#lines if $#lines > $start;
    }
    return %ranges;
}

sub fold_ranges {
    my @stack;
    my %ranges;
    for my $i (0 .. $#lines) {
        my $code = code_braces($lines[$i]);
        while ($code =~ /([{}])/g) {
            if ($1 eq '{') {
                push @stack, $i;
            } elsif (@stack) {
                my $start = pop @stack;
                $ranges{$start} = $i if $i > $start;
            }
        }
    }
    if (indentation_language()) {
        my %indent_ranges = indentation_ranges();
        for my $start (keys %indent_ranges) {
            $ranges{$start} = $indent_ranges{$start}
                if !exists($ranges{$start}) || $indent_ranges{$start} > $ranges{$start};
        }
    }
    return %ranges;
}

sub refresh_display_rows {
    return unless $layout_dirty;
    my %ranges = fold_ranges();
    for my $start (keys %folded_blocks) {
        delete $folded_blocks{$start}
            unless exists $ranges{$start} && $ranges{$start} > $start;
    }
    @display_rows = ();
    my $i = 0;
    while ($i <= $#lines) {
        if (exists $folded_blocks{$i} && $ranges{$i}) {
            push @display_rows, [$i, $ranges{$i}, 1, 1];
            $i = $ranges{$i} + 1;
        } else {
            push @display_rows, [$i, $i, exists($ranges{$i}) ? 1 : 0, 0];
            $i++;
        }
    }
    if ($soft_wrap) {
        my @wrapped;
        my $width = text_view_width();
        $width = 1 if $width < 1;
        for my $entry (@display_rows) {
            my ($start, $end, $foldable, $folded) = @$entry;
            if ($folded || $start != $end) {
                push @wrapped, $entry;
                next;
            }
            my $w = visual_width(expanded_line($lines[$start]));
            my $parts = $w ? int(($w + $width - 1) / $width) : 1;
            push @wrapped, [$start, $end, $foldable, 0, $_ * $width] for 0 .. $parts - 1;
        }
        @display_rows = @wrapped;
    }
    %display_index_by_row = ();
    for my $idx (0 .. $#display_rows) {
        my ($start, $end, undef, $folded) = @{ $display_rows[$idx] };
        if ($folded || $start != $end) {
            $display_index_by_row{$start} = $idx;
        } else {
            $display_index_by_row{$start} = $idx;
        }
    }
    $layout_dirty = 0;
}

sub current_display_index {
    return $display_index_by_row{$cur_y}
        if exists $display_index_by_row{$cur_y};
    for my $i (0 .. $#display_rows) {
        my ($start, $end) = @{ $display_rows[$i] }[0, 1];
        return $i if $cur_y >= $start && $cur_y <= $end;
    }
    return 0;
}

sub reveal_line {
    my ($target) = @_;
    my %ranges = fold_ranges();
    my $changed = 0;
    for my $start (keys %folded_blocks) {
        if ($target > $start && $target <= ($ranges{$start} // $start)) {
            delete $folded_blocks{$start};
            $changed = 1;
        }
    }
    if ($changed) { invalidate_layout(); refresh_display_rows(); }
}

sub toggle_fold {
    refresh_display_rows();
    my %ranges = fold_ranges();
    my ($best, $best_size);
    for my $start (keys %ranges) {
        my $end = $ranges{$start};
        next unless $cur_y >= $start && $cur_y <= $end;
        my $size = $end - $start;
        if (!defined($best_size) || $size < $best_size) {
            ($best, $best_size) = ($start, $size);
        }
    }
    if (defined $best) {
        if (exists $folded_blocks{$best}) {
            delete $folded_blocks{$best};
            $status_msg = "Bloque desplegado";
        } else {
            $folded_blocks{$best} = 1;
            $cur_y = $best;
            $cur_x = 0 if $cur_x > length($lines[$cur_y]);
            $status_msg = "Bloque plegado";
        }
        invalidate_layout();
        refresh_display_rows();
        ensure_visible();
    } else {
        $status_msg = "No hay bloque plegable en esta linea";
    }
}

sub unfold_all {
    %folded_blocks = ();
    invalidate_layout();
    refresh_display_rows();
    ensure_visible();
    $status_msg = "Todo desplegado";
}

sub fold_top_level {
    my %ranges = fold_ranges();
    %folded_blocks = ();
    for my $start (keys %ranges) {
        my $nested = 0;
        for my $outer (keys %ranges) {
            next if $outer == $start;
            if ($outer < $start && $ranges{$outer} >= $start) {
                $nested = 1;
                last;
            }
        }
        $folded_blocks{$start} = 1 unless $nested;
    }
    invalidate_layout();
    refresh_display_rows();
    ensure_visible();
    $status_msg = "Bloques principales plegados";
}

sub fold_all_blocks {
    my %ranges = fold_ranges();
    %folded_blocks = map { $_ => 1 } keys %ranges;
    invalidate_layout();
    refresh_display_rows();
    ensure_visible();
    $status_msg = "Todos los bloques plegados";
}

sub move_visible_line {
    my ($dir) = @_;
    refresh_display_rows();
    my $idx = current_display_index() + $dir;
    return if $idx < 0 || $idx > $#display_rows;
    my $old_x = $cur_x;
    $cur_y = $display_rows[$idx][0];
    $cur_x = $old_x;
    clamp_cursor();
    ensure_visible();
}

# --- Seleccion de texto ------------------------------------------------
my ($sel_anchor_y, $sel_anchor_x) = (0, 0);
my @clipboard_lines = ("");
my $clipboard_text = '';
my $clipboard_is_line = 0;

sub recovery_path {
    return '' unless $filename && $recovery_dir;
    my $absolute = File::Spec->rel2abs($filename);
    my $name = basename($filename);
    $name = 'untitled' unless defined($name) && length($name);
    my $key = substr(sha256_hex($absolute), 0, 16);
    return File::Spec->catfile($recovery_dir, "$name.$key.manus-recovery");
}

sub legacy_recovery_path {
    return $filename ? "$filename.manus-recovery" : '';
}

sub ensure_recovery_dir {
    return 0 unless $recovery_dir;
    return 1 if -d $recovery_dir;
    return eval { make_path($recovery_dir, { mode => 0700 }); 1 } ? 1 : 0;
}

sub recovery_data {
    my $data = join("\n", @lines);
    $data .= "\n" if @lines && (length($data) || @lines > 1) && $data !~ /\n\z/;
    return encode('UTF-8', $data);
}

sub write_recovery {
    my $path = recovery_path();
    return 0 unless $path && $dirty && ensure_recovery_dir();
    my $tmp = "$path.tmp-$$";
    my $fh;
    return 0 unless open $fh, '>:raw', $tmp;
    my $ok = print {$fh} recovery_data();
    $ok = 0 unless close $fh;
    if (!$ok || !rename($tmp, $path)) {
        unlink $tmp;
        return 0;
    }
    $last_autosave = time();
    return 1;
}

sub maybe_autosave {
    return unless $dirty && recovery_path();
    write_recovery() if time() - $last_autosave >= $autosave_interval;
}

sub remove_recovery {
    my $path = recovery_path();
    unlink $path if $path && -e $path;
    my $legacy = legacy_recovery_path();
    unlink $legacy if $legacy && -e $legacy;
}

sub offer_recovery {
    my $path = recovery_path();
    my $legacy = legacy_recovery_path();
    my @candidates = grep { $_ && -f $_ } ($path, $legacy);
    return unless @candidates;
    ($path) = sort { ((stat($b))[9] || 0) <=> ((stat($a))[9] || 0) } @candidates;
    my $recovery_mtime = (stat($path))[9] || 0;
    my $source_mtime = -f $filename ? ((stat($filename))[9] || 0) : 0;
    return unless $recovery_mtime > $source_mtime;

    my $answer = ask_input("Hay una recuperacion mas reciente. ¿Restaurarla? (s/N): ");
    if (I18n::yes($answer)) {
        my @recovered = load_file($path);
        @lines = @recovered if @recovered;
        $dirty = 1; invalidate_layout();
        $recovery_loaded = 1;
        $status_msg = "Cambios recuperados; guarda para conservarlos";
    } else {
        remove_recovery();
    }
}

sub selection_range {
    my ($ay, $ax, $cy, $cx) = ($sel_anchor_y, $sel_anchor_x, $cur_y, $cur_x);
    if ($ay > $cy || ($ay == $cy && $ax > $cx)) {
        return ($cy, $cx, $ay, $ax);
    }
    return ($ay, $ax, $cy, $cx);
}

sub selection_text {
    my ($y1, $x1, $y2, $x2) = selection_range();
    if ($y1 == $y2) {
        return (substr($lines[$y1], $x1, $x2 - $x1));
    }
    my @out;
    push @out, substr($lines[$y1], $x1);
    for my $i ($y1 + 1 .. $y2 - 1) {
        push @out, $lines[$i];
    }
    push @out, substr($lines[$y2], 0, $x2);
    return @out;
}

# Borra el texto seleccionado y deja el cursor en el punto de union.
# NO limpia $selecting: el llamador decide cuando cerrar la seleccion.
sub delete_selection {
    my ($y1, $x1, $y2, $x2) = selection_range();
    if ($y1 == $y2) {
        substr($lines[$y1], $x1, $x2 - $x1, '');
    } else {
        my $head = substr($lines[$y1], 0, $x1);
        my $tail = substr($lines[$y2], $x2);
        splice(@lines, $y1, $y2 - $y1 + 1, $head . $tail);
    }
    $cur_y = $y1;
    $cur_x = $x1;
}

# Si hay una seleccion activa, la borra y la cierra. Devuelve verdadero
# si hizo algo (para que el llamador sepa que el buffer cambio).
sub collapse_selection {
    return 0 unless $selecting;
    delete_selection();
    $selecting = 0;
    return 1;
}
# -----------------------------------------------------------------------

# --- Undo / Redo -----------------------------------------------------
my $UNDO_LIMIT = 200;
my $UNDO_BYTES_LIMIT = 32 * 1024 * 1024;
sub snapshot_size {
    my ($snap) = @_;
    return length(join("\n", @{ $snap->{lines} })) + 64;
}
sub snapshot {
    return { lines => [ @lines ], cur_y => $cur_y, cur_x => $cur_x };
}
sub push_undo {
    my $snap = snapshot();
    $snap->{_bytes} = snapshot_size($snap);
    push @undo_stack, $snap;
    $undo_bytes += $snap->{_bytes};
    while (@undo_stack > $UNDO_LIMIT || $undo_bytes > $UNDO_BYTES_LIMIT) {
        my $old = shift @undo_stack;
        $undo_bytes -= ($old->{_bytes} || 0);
    }
    @redo_stack = ();
}
sub discard_last_undo {
    return unless @undo_stack;
    my $snap = pop @undo_stack;
    $undo_bytes -= ($snap->{_bytes} || 0);
    $undo_bytes = 0 if $undo_bytes < 0;
}

sub apply_snapshot {
    my ($snap) = @_;
    @lines = @{ $snap->{lines} };
    $cur_y = $snap->{cur_y};
    $cur_x = $snap->{cur_x};
}

sub do_undo {
    if (@undo_stack) {
        push @redo_stack, snapshot();
        my $snap = pop @undo_stack;
        $undo_bytes -= ($snap->{_bytes} || 0);
        apply_snapshot($snap);
        $dirty = 1; invalidate_layout();
        $status_msg = "Deshecho";
    } else {
        $status_msg = "Nada que deshacer";
    }
}

sub do_redo {
    if (@redo_stack) {
        my $snap = snapshot();
        $snap->{_bytes} = snapshot_size($snap);
        push @undo_stack, $snap;
        $undo_bytes += $snap->{_bytes};
        apply_snapshot(pop @redo_stack);
        $dirty = 1; invalidate_layout();
        $status_msg = "Rehecho";
    } else {
        $status_msg = "Nada que rehacer";
    }
}
# -----------------------------------------------------------------------

sub gutter_width {
    return 0 unless $show_line_numbers;
    my $n = scalar(@lines);
    my $w = length("$n");
    return ($w < 3 ? 3 : $w) + 3;
}

sub clamp_cursor {
    $cur_y = 0 if $cur_y < 0;
    $cur_y = $#lines if $cur_y > $#lines;
    my $len = length($lines[$cur_y]);
    $cur_x = 0 if $cur_x < 0;
    $cur_x = $len if $cur_x > $len;
}

sub text_view_height {
    my $h = $max_y - 4;       # scrollbar + informacion + ayuda + mensajes
    return $h > 0 ? $h : 1;
}

sub text_view_width {
    my $w = $max_x - gutter_width() - 2 - panel_width(); # scrollbar + panel de archivos
    return $w > 0 ? $w : 1;
}

sub ensure_visible {
    refresh_display_rows();
    my $display_index = current_display_index();
    if ($display_rows[$display_index] && $cur_y > $display_rows[$display_index][0]) {
        $cur_y = $display_rows[$display_index][0];
        clamp_cursor();
    }
    my $view = text_view_height();
    if ($display_index < $scroll) {
        $scroll = $display_index;
    } elsif ($display_index - $scroll >= $view) {
        $scroll = $display_index - $view + 1;
    }
    $scroll = 0 if $scroll < 0;
    my $max_scroll = @display_rows - $view;
    $max_scroll = 0 if $max_scroll < 0;
    $scroll = $max_scroll if $scroll > $max_scroll;
}

sub move_cursor_left {
    if ($cur_x > 0) {
        $cur_x--;
    } elsif ($cur_y > 0) {
        $cur_y--;
        $cur_x = length($lines[$cur_y]);
        ensure_visible();
    }
    ensure_horizontal_visible();
}

sub move_cursor_right {
    my $line_length = length($lines[$cur_y]);
    if ($cur_x < $line_length) {
        $cur_x++;
    } elsif ($cur_y < $#lines) {
        $cur_y++;
        $cur_x = 0;
        ensure_visible();
    }
    ensure_horizontal_visible();
}

# Entrada inline: mantiene visible el editor y admite UTF-8 recibido por getch().
sub read_key {
    return shift @input_queue if @input_queue;
    my $k = getch();
    return undef unless defined $k;
    if ($bracketed_paste && $k eq "\x1b") {
        # Leer únicamente lo que ya está disponible para no convertir un
        # Esc normal en una espera. Los bytes restantes se conservan en la
        # cola si no forman el inicio del protocolo de pegado.
        nodelay(1);
        my @tail;
        while (1) {
            my $b = getch();
            last unless defined($b) && length($b) == 1;
            push @tail, $b;
        }
        nodelay(0);
        my $probe = join('', @tail);
        if ($probe =~ /^\[200~/) {
            # El prefijo restante después de leer ESC es exactamente
            # "[200~" (5 caracteres); usar 6 elimina la primera letra.
            my $payload = substr($probe, 5);
            while ($payload !~ /\e\[201~\z/) {
                my $b = getch();
                last unless defined $b;
                $payload .= $b;
            }
            if ($payload =~ s/\e\[201~\z//) {
                $paste_payload = decode('UTF-8', $payload, FB_DEFAULT);
                return "\0BRACKETED_PASTE";
            }
            # Secuencia incompleta: no insertar datos ambiguos.
            return "\x1b";
        }
        unshift @input_queue, @tail if @tail;
        return "\x1b";
    }
    return $k if length($k) != 1 || ord($k) < 128;
    my $n = ord($k);
    my $need = ($n >= 0xF0) ? 3 : ($n >= 0xE0 ? 2 : 1);
    my $bytes = $k;
    for (1 .. $need) {
        my $b = getch();
        last unless defined $b && length($b) == 1;
        $bytes .= $b;
    }
    return decode('UTF-8', $bytes, FB_DEFAULT);
}

# Pide una linea de texto en la barra inferior. Mientras se escribe, el foco
# del panel de archivos se suspende para que se vea el cursor del prompt.
sub ask_input {
    my $saved_focus = $panel_focus;
    $panel_focus = 0;
    my $answer = ask_input_raw(@_);     # (prompt, texto_inicial, ganchos)
    $panel_focus = $saved_focus;
    return $answer;
}

# $hooks (opcional): { key => sub ($tecla, \$respuesta) devuelve undef (no la
# atiende), 'handled', 'accept' o 'cancel'; change => sub ($respuesta) }.
sub ask_input_raw {
    my ($prompt, $initial, $hooks) = @_;
    $prompt = I18n::t($prompt);
    my $answer = defined($initial) ? $initial : '';
    while (1) {
        draw_screen();
        my $shown = " $prompt" . panel_show($answer);   # solo para dibujar; $answer no cambia
        row_put($max_y - 1, visual_slice($shown, 0, $max_x - 1), 1);
        my $input_x = visual_width($shown);
        $input_x = $max_x - 1 if $input_x >= $max_x;
        move($max_y - 1, $input_x);
        refresh();
        overlay_flush();
        my $k = read_key();
        if ($hooks && $hooks->{key} && defined $k) {
            my $r = $hooks->{key}->($k, \$answer);
            if (defined $r) {
                return $answer if $r eq 'accept';
                return '' if $r eq 'cancel';
                next;
            }
        }
        return $answer if !defined($k) || $k eq "\n" || $k eq "\r" || $k eq KEY_ENTER;
        return '' if $k eq "\x1b";
        if ($k eq KEY_RESIZE) {
            update_dimensions();
            next;
        }
        my $before = $answer;
        if ($k eq KEY_BACKSPACE || $k eq chr(127) || $k eq "\x08") {
            chop $answer if length $answer;
        } elsif ($k =~ /^[[:print:]\p{Print}]$/u) {
            $answer .= $k;
        }
        $hooks->{change}->($answer) if $hooks && $hooks->{change} && $answer ne $before;
    }
}

sub do_save {
    my ($fn) = @_;
    my $old_recovery = recovery_path();
    my $old_legacy_recovery = legacy_recovery_path();
    if (!$fn) {
        $fn = ask_input("Nombre del archivo a guardar: ");
        return 0 unless $fn;
    }
    my $data = join("\n", @lines);
    $data .= "\n" if @lines && (length($data) || @lines > 1) && $data !~ /\n\z/;

    # Guardar en el mismo directorio y renombrar al final mantiene la
    # atomicidad, pero un temporal nuevo nace con los permisos de umask.
    # Antes de reemplazarlo copiamos modo, propietario y grupo del archivo
    # existente. Esto evita que un script ejecutable pierda +x al guardarlo.
    # No seguimos enlaces simbólicos: reemplazar un enlace por un archivo
    # normal sería una sorpresa y podría modificar la ruta equivocada.
    my @st = lstat($fn) if -e $fn || -l $fn;
    if (@st && -l _) {
        $status_msg = "No se guarda sobre un enlace simbolico: $fn";
        return 0;
    }
    my ($old_mode, $old_uid, $old_gid) = @st ? ($st[2], $st[4], $st[5]) : (undef, undef, undef);
    my $dir = dirname($fn);
    my $base = basename($fn);
    my ($tmp, $fh);
    for my $try (0 .. 99) {
        my $candidate = File::Spec->catfile($dir, ".${base}.manus-tmp-$$-" . int(rand(1_000_000)) . "-$try");
        if (sysopen($fh, $candidate, O_WRONLY | O_CREAT | O_EXCL, 0600)) {
            $tmp = $candidate;
            last;
        }
    }
    unless ($tmp) {
        $status_msg = "Error al crear temporal: $!";
        return 0;
    }

    my $ok = print {$fh} encode('UTF-8', $data);
    $ok = 0 unless close $fh;
    unless ($ok) {
        unlink $tmp;
        $status_msg = "Error al escribir temporal: $!";
        return 0;
    }

    if (defined $old_mode) {
        # chown puede limpiar bits setuid/setgid; por eso chmod va después.
        unless (chown($old_uid, $old_gid, $tmp) &&
                chmod($old_mode & 07777, $tmp)) {
            my $err = $!;
            unlink $tmp;
            $status_msg = "No se pudieron conservar propietario/permisos: $err";
            return 0;
        }
    } else {
        # Para un archivo nuevo respeta la umask, como open(2) normalmente.
        my $mask = umask();
        umask($mask);
        chmod(0666 & ~$mask, $tmp);
    }

    unless (rename($tmp, $fn)) {
        my $err = $!;
        unlink $tmp;
        $status_msg = "Error al reemplazar el archivo: $err";
        return 0;
    }
    $filename = $fn;
    $dirty = 0;
    unlink $old_recovery if $old_recovery && $old_recovery ne recovery_path() && -e $old_recovery;
    unlink $old_legacy_recovery if $old_legacy_recovery && $old_legacy_recovery ne legacy_recovery_path() && -e $old_legacy_recovery;
    remove_recovery();
    $recovery_loaded = 0;
    $status_msg = "Guardado en $fn";
    return 1;
}

sub do_search {
    my $term = ask_input("Buscar (prefijo re: para regex): ");
    return unless $term;
    return unless set_search_pattern($term);
    find_next();
}

sub set_search_pattern {
    my ($term) = @_;
    $search_is_regex = ($term =~ s/^re://i) ? 1 : 0;
    $search_term = $term;
    if ($search_is_regex) {
        my $ok = eval { $search_regex = qr/$search_term/; 1 };
        unless ($ok) {
            $search_regex = undef;
            $status_msg = "Expresion regular invalida";
            return 0;
        }
    } else {
        $search_regex = undef;
    }
    return length($search_term) ? 1 : 0;
}

# Busca la siguiente aparicion de $search_term a partir de justo
# despues del cursor, recorriendo el resto de la linea actual, todas
# las lineas siguientes, y por ultimo (si no aparecio en ningun lado)
# el propio inicio de la linea actual, para cubrir el archivo completo
# sin importar donde este el cursor.
sub find_next_from {
    my ($start_y, $start_x, $wrap) = @_;
    return 0 unless length($search_term) && @lines;
    my $n = scalar @lines;
    my ($row, $from) = ($start_y, $start_x);
    for (my $offset = 0; $offset <= ($wrap ? $n : $n - 1); $offset++) {
        my $idx;
        if ($search_is_regex) {
            pos($lines[$row]) = $from;
            $idx = $-[0] if $lines[$row] =~ /$search_regex/g;
        } else {
            $idx = index($lines[$row], $search_term, $from);
        }
        if (defined($idx) && $idx >= 0) {
            reveal_line($row);
            $cur_y = $row; $cur_x = $idx; ensure_visible(); ensure_horizontal_visible();
            $status_msg = "Encontrado en linea " . ($cur_y + 1);
            return 1;
        }
        last if !$wrap && $row == $#lines;
        $row = ($row + 1) % $n; $from = 0;
    }
    $status_msg = "\"$search_term\" no encontrado";
    return 0;
}

sub find_next {
    return find_next_from($cur_y, $cur_x + 1, 1);
}
sub expand_replacement {
    my ($replacement, $line) = @_;
    return $replacement unless $search_is_regex;
    my $out = $replacement;
    $out =~ s/\\n/\n/g;
    $out =~ s/\\t/\t/g;
    $out =~ s/\$(\d+)/defined($1) && defined($-[ $1 ])
        ? substr($line, $-[ $1 ], $+[ $1 ] - $-[ $1 ]) : ''/ge;
    return $out;
}
# Buscar y reemplazar. Pregunta el termino, el reemplazo, y el modo:
#   t/todas      -> reemplaza todas las ocurrencias sin preguntar
#   s/si         -> reemplaza solo la primera ocurrencia encontrada
#   (cualquier otra respuesta, incluida vacia) -> confirma una por una;
#       en cualquier momento se puede escribir "todas" para aceptar
#       el resto automaticamente, o "q" para detenerse ahi.
sub do_replace {
    my $term = ask_input("Buscar (prefijo re: para regex): ");
    return unless length($term);
    my $repl = ask_input("Reemplazar con: ");
    my $ans  = lc(ask_input("Modo: [t]odas / [c]onfirmar cada una / [s]olo la siguiente (t/c/s): "));

    return unless set_search_pattern($term);
    push_undo();
    my $count = 0;

    if ($ans =~ /^(?:t|todas|a|all)$/) {
        for my $l (@lines) {
            if ($search_is_regex) {
                my $n = 0;
                $l =~ s/$search_regex/++$n, expand_replacement($repl, $l)/ge;
                $count += $n;
            } else {
                $count += ($l =~ s/\Q$search_term\E/$repl/g);
            }
        }
    } else {
        my $confirm_each = !($ans =~ /^(?:s|si|o|only|sim)$/);
        my ($next_y, $next_x) = ($cur_y, $cur_x + 1);
        while ($next_y <= $#lines) {
            $cur_y = $next_y; $cur_x = $next_x;
            last unless find_next_from($cur_y, $cur_x, 0);
            last if $cur_y < $next_y || ($cur_y == $next_y && $cur_x < $next_x);
            my $replace_this = 1;
            if ($confirm_each) {
                draw_screen();
                my $r = lc(ask_input(sprintf("Linea %d: ¿reemplazar? (s/n/todas/q): ", $cur_y + 1)));
                last if $r eq 'q';
                $confirm_each = 0 if $r =~ /^(?:todas|t|a|all)$/;
                $replace_this = 0 if $r =~ /^(?:n|no|nao|não)$/;
            }
            if ($replace_this) {
                my $match_len = length($search_term);
                if ($search_is_regex) {
                    pos($lines[$cur_y]) = $cur_x;
                    if ($lines[$cur_y] =~ /$search_regex/g && $-[0] == $cur_x) {
                        $match_len = $+[0] - $-[0];
                    }
                }
                my $replacement = $search_is_regex
                    ? expand_replacement($repl, $lines[$cur_y]) : $repl;
                substr($lines[$cur_y], $cur_x, $match_len, $replacement);
                $count++;
                my $advance = length($replacement) || $match_len || 1;
                $next_y = $cur_y; $next_x = $cur_x + $advance;
            } else {
                my $advance = length($search_term) || 1;
                $next_y = $cur_y; $next_x = $cur_x + $advance;
            }
            last if $ans =~ /^(?:s|si|o|only|sim)$/;
        }
    }

    if ($count) {
        $dirty = 1; invalidate_layout();
        $status_msg = "Reemplazadas $count ocurrencia" . ($count == 1 ? "" : "s");
    } else {
        discard_last_undo();  # nada cambio, no vale la pena un paso de undo
        $status_msg = "\"$term\" no encontrado";
    }
}

sub do_goto_line {
    my ($given) = @_;
    my $answer = defined $given ? $given : ask_input("Ir a linea: ");
    return unless $answer && $answer =~ /^\d+$/;
    my $target = $answer - 1;
    $target = 0 if $target < 0;
    $target = $#lines if $target > $#lines;
    $cur_y = $target;
    $cur_x = 0;
    ensure_visible();
    $status_msg = "Linea " . ($cur_y + 1);
}

sub goto_definition {
    my $name = ask_input("Definicion: ");
    return unless $name;
    for my $i (0 .. $#lines) {
        if ($lines[$i] =~ /\b(?:sub|def|function|class|func|fn)\s+\Q$name\E\b/) {
            reveal_line($i);
            $cur_y = $i; $cur_x = 0; ensure_visible();
            $status_msg = "Definicion encontrada en linea " . ($i + 1);
            return;
        }
    }
    $status_msg = "Definicion no encontrada: $name";
}

sub completion_keywords {
    my ($ext) = $filename =~ /\.([^.\/]+)$/;
    $ext = lc($ext // '');
    return qw(def class import from as if elif else for while in try except finally return True False None and or not lambda with yield async await) if $ext =~ /^py/;
    return qw(sub my our use package if elsif else unless while for foreach return undef defined eq ne and or not) if $ext eq 'pl' || $ext eq 'pm';
    return qw(const let var function class import export if else for while return async await true false null undefined) if $ext =~ /^(?:js|jsx|ts|tsx)$/;
    return qw(if then else fi for while do done case esac function in); 
}

sub reset_completion {
    @completion_candidates = ();
    $completion_prefix = '';
    $completion_start = -1;
    $completion_length = 0;
    $completion_index = -1;
}

sub autocomplete_word {
    return if $readonly;
    my ($prefix) = substr($lines[$cur_y], 0, $cur_x) =~ /([A-Za-z_][A-Za-z0-9_]*)$/;
    return unless defined($prefix) && length($prefix) >= 1;
    my $start = $cur_x - length($prefix);
    my $cycling = @completion_candidates && $start == $completion_start
        && $completion_index >= 0
        && $prefix eq $completion_candidates[$completion_index];
    if (!$cycling) {
        my %seen;
        for my $line (@lines) {
            while ($line =~ /\b([A-Za-z_][A-Za-z0-9_]*)\b/g) {
                $seen{$1} = 1 if index($1, $prefix) == 0;
            }
        }
        $seen{$_} = 1 for completion_keywords();
        @completion_candidates = sort grep { $_ ne $prefix && index($_, $prefix) == 0 } keys %seen;
        $completion_prefix = $prefix;
        $completion_start = $start;
        $completion_length = length($prefix);
        $completion_index = -1;
    }
    unless (@completion_candidates) {
        $status_msg = "Sin sugerencias para $prefix";
        return;
    }
    $completion_index = ($completion_index + 1) % @completion_candidates;
    my $completion = $completion_candidates[$completion_index];
    push_undo() if $completion_index == 0;
    substr($lines[$cur_y], $completion_start, $completion_length, $completion);
    $cur_x = $completion_start + length($completion);
    $completion_length = length($completion);
    $dirty = 1; invalidate_layout();
    $status_msg = sprintf("Sugerencia %d/%d: %s (Ctrl+Space otra)",
        $completion_index + 1, scalar(@completion_candidates), $completion);
}

sub command_palette {
    my $raw = ask_input("Comando (save, undo, redo, goto, theme, pantalla): ");
    $raw = '' unless defined $raw;
    $raw =~ s/^\s+|\s+$//g;
    return if $raw eq '';                         # Esc o Enter sin escribir: cancelar en silencio
    my $cmd = lc($raw);
    return if cmd_blocked_by_readonly($cmd);
    if ($cmd eq 'save' || $cmd eq 'guardar') {
        do_save($filename || '');
    } elsif ($cmd eq 'undo' || $cmd eq 'deshacer') {
        do_undo();
    } elsif ($cmd eq 'redo' || $cmd eq 'rehacer') {
        do_redo();
    } elsif ($cmd =~ /^(?:goto|ir)\s+(\d+)$/) {
        do_goto_line($1);
    } elsif ($cmd eq 'fold' || $cmd eq 'plegar') {
        toggle_fold();
    } elsif ($cmd eq 'unfold' || $cmd eq 'desplegar') {
        unfold_all();
    } elsif ($cmd eq 'fold-top' || $cmd eq 'plegar-nivel-1') {
        fold_top_level();
    } elsif ($cmd eq 'fold-all' || $cmd eq 'plegar-todo') {
        fold_all_blocks();
    } elsif ($cmd eq 'comment' || $cmd eq 'comentar') {
        toggle_comment();
    } elsif ($cmd eq 'mark' || $cmd eq 'marcar') {
        toggle_bookmark();
    } elsif ($cmd eq 'next-mark' || $cmd eq 'siguiente-marca') {
        next_bookmark();
    } elsif ($cmd eq 'messages' || $cmd eq 'mensajes') {
        my @recent = @status_history > 5 ? @status_history[-5 .. -1] : @status_history;
        $status_msg = @recent ? "Historial: " . join(" | ", map { I18n::t($_) } @recent) : "Historial de mensajes vacio";
    } elsif ($cmd eq 'trim' || $cmd eq 'quitar-espacios') {
        trim_trailing();
    } elsif ($cmd eq 'tab' || $cmd eq 'siguiente') {
        next_tab();
    } elsif ($cmd =~ /^tab\s+(.+)$/) {
        my ($path) = $raw =~ /^\s*tab\s+(.+?)\s*$/i;      # la ruta se respeta tal cual (no en minusculas)
        open_tab(defined($path) ? $path : $1);
    } elsif ($cmd eq 'next' || $cmd eq 'siguiente') {
        next_tab();
    } elsif ($cmd eq 'files' || $cmd eq 'archivos' || $cmd eq 'panel') {
        panel_enter();
    } elsif ($cmd =~ /^(?:guides|guias)(?:\s+(on|off|auto|si|no))?$/) {
        my $arg = $1 // '';
        if    ($arg eq 'on'  || $arg eq 'si') { $guides_override{$filename} = 1; }
        elsif ($arg eq 'off' || $arg eq 'no') { $guides_override{$filename} = 0; }
        elsif ($arg eq 'auto')                { delete $guides_override{$filename}; }
        $status_msg = guides_status();
    } elsif ($cmd eq 'pantalla' || $cmd eq 'screen') {
        $status_msg = screen_info();
    } elsif ($cmd eq 'def' || $cmd eq 'definicion') {
        goto_definition();
    } elsif ($cmd eq 'wrap' || $cmd eq 'soft-wrap') {
        $soft_wrap = !$soft_wrap;
        $hscroll = 0;
        invalidate_layout();
        refresh_display_rows();
        ensure_visible();
        $status_msg = $soft_wrap ? "Soft-wrap activado" : "Soft-wrap desactivado";
    } elsif ($cmd eq 'readonly' || $cmd eq 'solo lectura') {
        $readonly = !$readonly;
        $status_msg = $readonly ? "Solo lectura activado" : "Solo lectura desactivado";
    } elsif ($cmd eq 'system-paste' || $cmd eq 'pegar-sistema') {
        import_system_clipboard();
    } elsif ($cmd eq 'sort' || $cmd eq 'ordenar') {
        sort_lines();
    } elsif ($cmd eq 'upper' || $cmd eq 'mayusculas') {
        transform_current_line('upper');
    } elsif ($cmd eq 'lower' || $cmd eq 'minusculas') {
        transform_current_line('lower');
    } elsif ($cmd eq 'match' || $cmd eq 'pareja') {
        match_bracket();
    } elsif ($cmd =~ /^(?:syntax|sintaxis)(?:\s+(\S+))?$/) {
        syn_command($1);
    } elsif ($cmd =~ /^(?:theme|tema)(?:\s+(\S+))?$/) {
        syn_theme_command($1);
    } elsif ($cmd =~ /^(?:cursorline|linea-actual)(?:\s+(on|off|si|no))?$/) {
        syn_toggle_opt('Linea actual resaltada', 'cursorline', $1);
    } elsif ($cmd =~ /^(?:autopair|autocierre)(?:\s+(on|off|si|no))?$/) {
        syn_toggle_opt('Autocierre de delimitadores', 'autopair', $1);
    } elsif ($cmd =~ /^(?:wordhl|palabra)(?:\s+(on|off|si|no))?$/) {
        syn_toggle_opt("Resaltado de la palabra bajo el cursor", "wordhl", $1);
    } elsif ($cmd =~ /^(?:trailing|espacios)(?:\s+(on|off|si|no))?$/) {
        syn_toggle_opt("Marca de espacios finales", "trailing", $1);
    } elsif ($cmd =~ /^(?:matchbrackets|resaltar-pareja)(?:\s+(on|off|si|no))?$/) {
        syn_toggle_opt('Resaltado de pareja', 'matchbr', $1);
    } elsif ($cmd =~ /^(?:brackets|parejas)(?:\s+(depth|type|nivel|tipo))?$/) {
        my $m = $1 // ($Syn::Lexer::BR_MODE eq 'depth' ? 'type' : 'depth');
        Syn::set_bracket_mode($m =~ /^(?:type|tipo)$/ ? 'type' : 'depth');
        $status_msg = "Colores de parejas por " . ($Syn::Lexer::BR_MODE eq 'type' ? "tipo" : "nivel") . " activado";
    } elsif ($cmd eq 'recientes') {
        my @recent;
        if (open my $fh, '<:raw', $recent_file) { @recent = <$fh>; close $fh; }
        chomp @recent;
        $status_msg = @recent ? "Recientes: " . join(' | ', @recent[0 .. (@recent > 3 ? 2 : $#recent)]) : "Sin archivos recientes";
    } elsif (!cmd_extra($cmd, $raw)) {
        $status_msg = "Comando no reconocido (escriba help para ver la lista)";
    }
    return;
}

# ---- Comandos adicionales de F5 (manual: libro de comandos) ----
# Comandos que modifican el texto o el archivo: se bloquean en modo solo lectura.
my %RO_BLOCKED = map { $_ => 1 } qw(
    save guardar undo deshacer redo rehacer trim quitar-espacios comment comentar sort ordenar upper mayusculas
    lower minusculas save-as guardar-como reload recargar insert insertar dup duplicar join unir reverse invertir
    dedupe sin-repetidas unique unicas delblank quitar-vacias squeeze compactar sort-r ordenar-inverso sort-n
    ordenar-numerico sort-u ordenar-unico title capitalizar detab expandir-tabs entab tabular fmt reformatear
    date fecha time hora datetime fecha-hora
);

sub cmd_blocked_by_readonly {
    my ($cmd) = @_;
    return 0 unless $readonly;
    my ($name) = $cmd =~ /^(\S+)/;
    return 0 unless defined $name && $RO_BLOCKED{$name};
    $status_msg = "Solo lectura: comando '$name' bloqueado (use el comando readonly para desactivarlo)";
    return 1;
}

# Rango de trabajo: la seleccion (lineas completas) o todo el documento.
sub cmd_scope {
    if ($selecting) { my ($y1, undef, $y2) = selection_range(); return ($y1, $y2, 1) }
    return (0, $#lines, 0);
}

# Sustituye lineas $y1..$y2 por @new. Devuelve 0 (sin tocar nada) si no hay cambios.
sub cmd_replace_lines {
    my ($y1, $y2, @new) = @_;
    my @old = @lines[$y1 .. $y2];
    return 0 if @old == @new && join("\0", @old) eq join("\0", @new);
    push_undo();
    splice(@lines, $y1, $y2 - $y1 + 1, @new);
    @lines = ('') unless @lines;
    $selecting = 0;
    $cur_y = $#lines if $cur_y > $#lines;
    clamp_cursor();
    $dirty = 1; invalidate_layout(); refresh_display_rows(); ensure_visible();
    return 1;
}

sub cmd_expand_path {
    my ($p) = @_;
    $p =~ s/^~(?=\/|$)/$ENV{HOME}/ if defined $ENV{HOME};
    return $p;
}

sub cmd_confirm {
    my ($question) = @_;
    my $a = ask_input("$question (s/N): ");
    return I18n::yes($a);
}

sub cmd_extra {
    my ($cmd, $raw) = @_;
    my ($name, $arg)  = $cmd =~ /^(\S+)(?:\s+(.*))?$/s;
    my (undef, $rarg) = $raw =~ /^(\S+)(?:\s+(.*))?$/s;
    return 0 unless defined $name;
    $arg //= ''; $rarg //= '';

    if ($name eq 'goto' || $name eq 'ir') {
        if ($arg eq '') { do_goto_line() } else { $status_msg = "Uso: goto N (numero de linea)" }
        return 1;
    }
    if ($name eq 'top' || $name eq 'inicio')  { $cur_y = 0; $cur_x = 0; ensure_visible(); $status_msg = "Inicio del documento"; return 1 }
    if ($name eq 'bottom' || $name eq 'fin')  { $cur_y = $#lines; $cur_x = length($lines[$cur_y]); ensure_visible(); $status_msg = "Final del documento"; return 1 }
    if ($name eq 'stats' || $name eq 'estadisticas') { show_stats(); return 1 }
    if ($name eq 'info') { cmd_info(); return 1 }
    if ($name eq 'help' || $name eq 'ayuda' || $name eq 'commands' || $name eq 'comandos') { show_help(); return 1 }
    if ($name eq 'numbers' || $name eq 'numeros') {
        $show_line_numbers = $arg =~ /^(?:on|si)$/ ? 1 : $arg =~ /^(?:off|no)$/ ? 0 : !$show_line_numbers;
        $status_msg = "Numeros de linea " . ($show_line_numbers ? "activado" : "desactivado");
        return 1;
    }
    if ($name eq 'tabwidth' || $name eq 'ancho-tab') {
        if ($arg =~ /^(\d+)$/ && $1 >= 1 && $1 <= 16) {
            $indent_width = $1 + 0;
            invalidate_layout(); refresh_display_rows(); ensure_visible();
            $status_msg = "Ancho de tabulacion: $indent_width";
        } else { $status_msg = "Uso: tabwidth N (de 1 a 16). Actual: $indent_width" }
        return 1;
    }
    if ($name eq 'copy-all' || $name eq 'copiar-todo') { cmd_copy_all(); return 1 }
    if ($name eq 'date'     || $name eq 'fecha')       { cmd_stamp('date'); return 1 }
    if ($name eq 'time'     || $name eq 'hora')        { cmd_stamp('time'); return 1 }
    if ($name eq 'datetime' || $name eq 'fecha-hora')  { cmd_stamp('datetime'); return 1 }
    if ($name eq 'dup'      || $name eq 'duplicar')    { cmd_dup(); return 1 }
    if ($name eq 'join'     || $name eq 'unir')        { cmd_join(); return 1 }
    if ($name eq 'title'    || $name eq 'capitalizar') { cmd_title(); return 1 }
    if ($name eq 'reverse'  || $name eq 'invertir')    { cmd_line_op('reverse'); return 1 }
    if ($name eq 'dedupe'   || $name eq 'sin-repetidas') { cmd_line_op('dedupe'); return 1 }
    if ($name eq 'unique'   || $name eq 'unicas')      { cmd_line_op('unique'); return 1 }
    if ($name eq 'delblank' || $name eq 'quitar-vacias') { cmd_line_op('delblank'); return 1 }
    if ($name eq 'squeeze'  || $name eq 'compactar')   { cmd_line_op('squeeze'); return 1 }
    if ($name eq 'sort-r'   || $name eq 'ordenar-inverso')   { cmd_line_op('sort-r'); return 1 }
    if ($name eq 'sort-n'   || $name eq 'ordenar-numerico')  { cmd_line_op('sort-n'); return 1 }
    if ($name eq 'sort-u'   || $name eq 'ordenar-unico')     { cmd_line_op('sort-u'); return 1 }
    if ($name eq 'detab'    || $name eq 'expandir-tabs')     { cmd_line_op('detab'); return 1 }
    if ($name eq 'entab'    || $name eq 'tabular')           { cmd_line_op('entab'); return 1 }
    if ($name eq 'fmt'      || $name eq 'reformatear') { cmd_fmt($arg); return 1 }
    if ($name eq 'reload'   || $name eq 'recargar')    { cmd_reload(); return 1 }
    if ($name eq 'save-as'  || $name eq 'guardar-como') { cmd_save_as($rarg); return 1 }
    if ($name eq 'insert'   || $name eq 'insertar')    { cmd_insert_file($rarg); return 1 }
    if ($name eq 'export'   || $name eq 'exportar')    { cmd_export($rarg); return 1 }
    if ($name eq 'formats'  || $name eq 'formatos') {
        $status_msg = "Formatos de export: " . join(', ', Syn::Export::formats()) . " | export FORMATO [RUTA] [-n] [claro|oscuro|mono]";
        return 1;
    }
    if ($name eq 'language' || $name eq 'idioma' || $name eq 'lang') { cmd_language($arg, $rarg); return 1 }
    if ($name eq 'reset' || $name eq 'restablecer') { cmd_reset(); return 1 }
    return 0;
}

sub cmd_info {
    my $lang = $Syn::CUR_PROF ? $Syn::CUR_PROF->{name} : 'sin sintaxis';
    my $state = $readonly ? 'solo lectura' : $dirty ? 'con cambios sin guardar' : 'sin cambios';
    if ($filename ne '' && -e $filename) {
        my @st = stat($filename);
        my $abs = File::Spec->rel2abs($filename);
        $status_msg = sprintf("%s | %d bytes | permisos %04o | modificado %s | %d lineas | %s | %s",
            $abs, $st[7], $st[2] & 07777, POSIX::strftime("%Y-%m-%d %H:%M", localtime($st[9])), scalar(@lines), $lang, $state);
    } else {
        $status_msg = sprintf("%s | aun no existe en disco | %d lineas | %s | %s",
            $filename ne '' ? $filename : '[Sin nombre]', scalar(@lines), $lang, $state);
    }
}

sub cmd_copy_all {
    $clipboard_text = join("\n", @lines) . "\n";
    @clipboard_lines = split /\n/, $clipboard_text, -1;
    $clipboard_is_line = 0;
    my $prog = write_system_clipboard();
    $status_msg = sprintf("Documento copiado (%d lineas)%s", scalar(@lines), $prog ? " al portapapeles del sistema" : " (solo copia interna)");
}

sub cmd_stamp {
    my ($kind) = @_;
    my @t = localtime;
    my $d = sprintf('%04d-%02d-%02d', $t[5] + 1900, $t[4] + 1, $t[3]);
    my $h = sprintf('%02d:%02d:%02d', $t[2], $t[1], $t[0]);
    insert_pasted_text($kind eq 'date' ? $d : $kind eq 'time' ? $h : "$d $h");
    $status_msg = "Insertado: " . ($kind eq 'date' ? $d : $kind eq 'time' ? $h : "$d $h");
}

sub cmd_dup {
    my ($y1, $y2) = $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y);
    my $n = $y2 - $y1 + 1;
    push_undo();
    splice(@lines, $y2 + 1, 0, @lines[$y1 .. $y2]);
    $cur_y += $n unless $selecting;
    $selecting = 0;
    $dirty = 1; invalidate_layout(); refresh_display_rows(); ensure_visible();
    $status_msg = $n == 1 ? "Linea duplicada" : "$n lineas duplicadas";
}

sub cmd_join {
    my ($y1, $y2) = $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y + 1);
    $y2 = $#lines if $y2 > $#lines;
    if ($y2 <= $y1) { $status_msg = "No hay lineas que unir"; return }
    my @parts = @lines[$y1 .. $y2];
    my $first = shift @parts; $first =~ s/\s+$//;
    my @rest = grep { length } map { s/^\s+|\s+$//gr } @parts;
    return unless cmd_replace_lines($y1, $y2, join(' ', $first, @rest));
    ($cur_y, $cur_x) = ($y1, 0);
    $status_msg = ($y2 - $y1 + 1) . " lineas unidas";
}

sub cmd_title {
    my ($y1, $y2) = $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y);
    my @new = map { s/(\w[\w']*)/\u\L$1/gr } @lines[$y1 .. $y2];
    if (cmd_replace_lines($y1, $y2, @new)) { $status_msg = "Texto en formato Titulo" }
    else { $status_msg = "Sin cambios: ya estaba en formato Titulo" }
}

# Operaciones sobre lineas: trabajan sobre la seleccion o, si no hay, sobre TODO el documento.
sub cmd_line_op {
    my ($op) = @_;
    my ($y1, $y2, $sel) = cmd_scope();
    my @old = @lines[$y1 .. $y2];
    my @new;
    my $w = $indent_width;
    if    ($op eq 'reverse')  { @new = reverse @old }
    elsif ($op eq 'dedupe')   { for (@old) { push @new, $_ unless @new && $new[-1] eq $_ } }
    elsif ($op eq 'unique')   { my %seen; @new = grep { !$seen{$_}++ } @old }
    elsif ($op eq 'delblank') { @new = grep { /\S/ } @old }
    elsif ($op eq 'squeeze')  { my $prev_blank = 0; for (@old) { my $b = /\S/ ? 0 : 1; push @new, $_ unless $b && $prev_blank; $prev_blank = $b } }
    elsif ($op eq 'sort-r')   { @new = sort { lc($b) cmp lc($a) || $b cmp $a } @old }
    elsif ($op eq 'sort-n')   {
        my $key = sub { $_[0] =~ /(-?\d+(?:\.\d+)?)/ ? $1 + 0 : 0 };
        @new = sort { $key->($a) <=> $key->($b) || lc($a) cmp lc($b) || $a cmp $b } @old;
    }
    elsif ($op eq 'sort-u')   { my %seen; @new = grep { !$seen{$_}++ } sort { lc($a) cmp lc($b) || $a cmp $b } @old }
    elsif ($op eq 'detab')    { @new = map { index($_, "\t") >= 0 ? expanded_line($_) : $_ } @old }
    elsif ($op eq 'entab')    {
        my $re = qr/^((?: {$w})+)/;
        @new = map { s{$re}{"\t" x (length($1) / $w)}er } @old;
    }
    my $scope = $sel ? "seleccion" : "todo el documento";
    @new = ('') unless @new;
    if (cmd_replace_lines($y1, $y2, @new)) {
        my %msg = (reverse => "Lineas invertidas", dedupe => "Repetidas consecutivas quitadas", unique => "Duplicadas quitadas",
                   delblank => "Lineas vacias quitadas", squeeze => "Lineas vacias compactadas", 'sort-r' => "Orden inverso aplicado",
                   'sort-n' => "Orden numerico aplicado", 'sort-u' => "Orden alfabetico sin duplicados",
                   detab => "Tabuladores convertidos en espacios", entab => "Espacios iniciales convertidos en tabuladores");
        $status_msg = "$msg{$op} ($scope: " . scalar(@old) . " -> " . scalar(@new) . " lineas)";
    } else {
        $status_msg = "Sin cambios ($scope)";
    }
}

sub cmd_fmt {
    my ($arg) = @_;
    my $width = 72;
    if ($arg ne '') {
        if ($arg =~ /^(\d+)$/ && $1 >= 20 && $1 <= 400) { $width = $1 + 0 }
        else { $status_msg = "Uso: fmt [N] con N entre 20 y 400 (por defecto 72)"; return }
    }
    my ($y1, $y2);
    if ($selecting) { ($y1, $y2) = (selection_range())[0, 2] }
    else {
        if ($lines[$cur_y] !~ /\S/) { $status_msg = "No hay parrafo en la linea actual"; return }
        ($y1, $y2) = ($cur_y, $cur_y);
        $y1-- while $y1 > 0 && $lines[$y1 - 1] =~ /\S/;
        $y2++ while $y2 < $#lines && $lines[$y2 + 1] =~ /\S/;
    }
    my (@new, @para);
    my $flush = sub {
        return unless @para;
        my ($indent) = $para[0] =~ /^(\s*)/;
        my @words = map { split ' ', $_ } @para;
        my ($line, $first) = ($indent, 1);
        for my $word (@words) {
            if    ($first) { $line .= $word; $first = 0 }
            elsif (length($line) + 1 + length($word) <= $width) { $line .= " $word" }
            else  { push @new, $line; $line = $indent . $word }
        }
        push @new, $line;
        @para = ();
    };
    for my $i ($y1 .. $y2) {
        if ($lines[$i] =~ /\S/) { push @para, $lines[$i] } else { $flush->(); push @new, '' }
    }
    $flush->();
    if (cmd_replace_lines($y1, $y2, @new)) { $status_msg = "Texto reformateado a $width columnas" }
    else { $status_msg = "Sin cambios: ya estaba a $width columnas" }
}

sub cmd_reload {
    if ($filename eq '' || !-e $filename) { $status_msg = "No existe el archivo en disco para recargar"; return }
    if ($dirty && !cmd_confirm("Se perderan los cambios sin guardar (Ctrl+Z los recupera). ¿Recargar desde disco?")) {
        $status_msg = "Recarga cancelada"; return;
    }
    my @new = eval { load_file($filename) };
    if ($@) { (my $e = $@) =~ s/ at \S+ line \d+\.?\s*$//; $e =~ s/\s+$//; $status_msg = "Error al recargar: $e"; return }
    push_undo();
    @lines = @new; @lines = ('') unless @lines;
    $selecting = 0; $dirty = 0;
    clamp_cursor(); invalidate_layout(); refresh_display_rows(); ensure_visible();
    $status_msg = "Archivo recargado desde disco (Ctrl+Z recupera la version anterior)";
}

sub cmd_save_as {
    my ($path) = @_;
    $path = ask_input("Guardar como: ") if !defined $path || $path eq '';
    return unless defined $path && $path ne '';
    $path = cmd_expand_path($path);
    if (-d $path) { $status_msg = "Error: la ruta es un directorio: $path"; return }
    if (-e $path && File::Spec->rel2abs($path) ne File::Spec->rel2abs($filename // '')
        && !cmd_confirm("Ya existe $path. ¿Sobrescribir?")) { $status_msg = "Se cancelo el guardado"; return }
    do_save($path);
}

sub cmd_insert_file {
    my ($path) = @_;
    $path = ask_input("Insertar archivo: ") if !defined $path || $path eq '';
    return unless defined $path && $path ne '';
    $path = cmd_expand_path($path);
    if (!-f $path)  { $status_msg = "Error: no existe el archivo: $path"; return }
    if (!-r $path)  { $status_msg = "Error: sin permiso de lectura: $path"; return }
    my $size = -s $path;
    if ($size > 10 * 1024 * 1024) { $status_msg = "Error: el archivo supera 10 MB: $path"; return }
    my $raw = '';
    if (open my $fh, '<:raw', $path) { local $/; $raw = <$fh> // ''; close $fh }
    else { $status_msg = "Error al leer $path: $!"; return }
    if (index($raw, "\0") >= 0) { $status_msg = "Error: parece un archivo binario: $path"; return }
    my $text = decode('UTF-8', $raw, FB_DEFAULT);
    $text =~ s/\r\n?/\n/g;
    $text =~ s/\n\z//;
    insert_pasted_text($text);
    $status_msg = sprintf("Insertado: %s (%d lineas)", $path, 1 + ($text =~ tr/\n//));
}

sub cmd_export {
    my ($rarg) = @_;
    my @tok = split ' ', $rarg // '';
    my $fmt = lc(shift(@tok) // '');
    my @fmts = Syn::Export::formats();
    if ($fmt eq '') { $status_msg = "Uso: export FORMATO [RUTA] [-n] [claro|oscuro|mono] | formatos: " . join(', ', @fmts); return }
    $fmt = 'md' if $fmt eq 'markdown';
    $fmt = 'ansi' if $fmt eq 'ans';
    unless (grep { $_ eq $fmt } @fmts) { $status_msg = "Formato desconocido: $fmt (" . join(', ', @fmts) . ")"; return }

    my ($numbers, $theme, @ptok) = (0, $Syn::OPT{export_theme} // 'light');
    for my $t (@tok) {
        if    ($t =~ /^(?:-n|--numeros|numeros)$/i)        { $numbers = 1 }
        elsif ($t =~ /^(?:claro|light)$/i)                 { $theme = 'light' }
        elsif ($t =~ /^(?:oscuro|escuro|dark|default)$/i)         { $theme = 'default' }
        elsif ($t =~ /^mono$/i)                            { $theme = 'mono' }
        else                                               { push @ptok, $t }
    }
    my $path = join(' ', @ptok);
    my $ext = Syn::Export::ext($fmt);
    if ($path eq '') {
        if ($filename ne '') {
            ($path = $filename) =~ s/\.[^.\/]+$//;
            my $cand = "$path.$ext";
            $cand = "$path.export.$ext" if $filename =~ /\.\Q$ext\E$/i;
            $path = $cand;
        } else { $path = "sin-titulo.$ext" }
    }
    $path = cmd_expand_path($path);

    my $abs = File::Spec->rel2abs($path);
    if ($filename ne '' && $abs eq File::Spec->rel2abs($filename)) { $status_msg = "Error: no se exporta sobre el archivo abierto: $path"; return }
    my $dir = dirname($abs);
    if (!-d $dir)  { $status_msg = "Error: no existe el directorio: $dir"; return }
    if (-d $abs)   { $status_msg = "Error: la ruta es un directorio: $path"; return }
    if (-l $abs)   { $status_msg = "Error: no se escribe sobre un enlace simbolico: $path"; return }
    if (-e $abs && !cmd_confirm("Ya existe $path. ¿Sobrescribir?")) { $status_msg = "Exportacion cancelada"; return }

    my ($y1, $y2, $sel) = cmd_scope();
    my ($all_runs, $lang) = Syn::export_runs(\@lines, $filename);
    my %o = (lines => [@lines[$y1 .. $y2]], runs => [@{$all_runs}[$y1 .. $y2]], title => ($filename ne '' ? basename($filename) : 'sin-titulo'),
             lang => $lang, theme => $theme, numbers => $numbers, tabw => $indent_width);
    my ($data, $binary) = eval { Syn::Export::render($fmt, \%o) };
    if ($@ || !defined $data) { (my $e = $@ || 'sin datos') =~ s/ at \S+ line \d+\.?\s*$//; $e =~ s/\s+$//; $status_msg = "Error al exportar: $e"; return }
    $data = encode('UTF-8', $data) unless $binary;

    my $tmp = "$abs.tmp-$$";
    my ($ok, $fh) = (0);
    if (open($fh, '>:raw', $tmp)) { $ok = print({$fh} $data); $ok = 0 unless close($fh) }
    unless ($ok && rename($tmp, $abs)) { my $err = $!; unlink $tmp; $status_msg = "Error al escribir $path: $err"; return }
    $status_msg = sprintf("Exportado a %s (%s, %d lineas%s, %.1f KB)", $path, $fmt, scalar @{ $o{lines} }, $sel ? ", solo seleccion" : "", length($data) / 1024);
}

# ---- Idioma de la interfaz (comandos language y reset) ----
# Lista interactiva de idiomas: devuelve el codigo elegido (o 'auto'), o undef si se cancela.
sub choose_language {
    my @langs = (I18n::languages(), ['auto', 'Auto']);
    my $sel = 0;
    for my $i (0 .. $#langs) { $sel = $i if $langs[$i][0] eq $I18n::lang }
    while (1) {
        clear();
        attron(A_REVERSE);
        my $title = " " . I18n::t("Seleccione el idioma") . " ";
        caddstr(0, 0, substr($title . (" " x $max_x), 0, $max_x - 1));
        attroff(A_REVERSE);
        for my $i (0 .. $#langs) {
            my $y = 2 + $i;
            last if $y >= $max_y - 2;
            my $cur = $langs[$i][0] eq $I18n::lang ? '  *' : '';
            my $line = sprintf(" %-3s %-6s %s%s", $i == $sel ? '>' : ' ', $langs[$i][0], $langs[$i][1], $cur);
            attron(A_REVERSE) if $i == $sel;
            caddstr($y, 2, substr($line . (" " x 40), 0, 40));
            attroff(A_REVERSE) if $i == $sel;
        }
        attron(A_REVERSE);
        my $foot = " " . I18n::t("Flechas: mover | Enter: elegir | Esc: cancelar") . " ";
        caddstr($max_y - 1, 0, substr($foot . (" " x $max_x), 0, $max_x - 1));
        attroff(A_REVERSE);
        refresh();
        my $k = read_key();
        next unless defined $k;
        return undef if $k eq "\x1b" || $k eq 'q' || $k eq 'Q';
        return $langs[$sel][0] if $k eq "\n" || $k eq "\r" || $k eq KEY_ENTER;
        if    ($k eq KEY_UP)   { $sel-- if $sel > 0 }
        elsif ($k eq KEY_DOWN) { $sel++ if $sel < $#langs }
        elsif ($k eq KEY_HOME) { $sel = 0 }
        elsif ($k eq KEY_END)  { $sel = $#langs }
        elsif ($k =~ /^[1-9]$/ && $k <= @langs) { $sel = $k - 1 }
        elsif ($k eq KEY_RESIZE) { update_dimensions() }
    }
}

sub cmd_language {
    my ($arg, $rarg) = @_;
    $arg = '' unless defined $arg;
    if ($arg eq '') {
        my $c = choose_language();
        return unless defined $c;
        $arg = $c;
    }
    if ($arg =~ /^(?:list|lista)$/) {
        $status_msg = "Idiomas: " . join(', ', map { "$_->[0] ($_->[1])" } I18n::languages());
        return;
    }
    if ($arg =~ /^(?:status|estado|\?)$/) {
        $status_msg = sprintf("Idioma: %s (%s) | disponibles: %s | language CODIGO, auto, list, template, reset",
            I18n::name_of($I18n::lang), $I18n::lang, join(', ', map { $_->[0] } I18n::languages()));
        return;
    }
    if ($arg =~ /^(?:reset|restablecer)$/) { cmd_reset(); return }
    if ($arg =~ /^(?:reload|recargar)$/) {
        I18n::load_dir($I18n::LANG_DIR);
        $status_msg = "Idiomas: " . join(', ', map { "$_->[0] ($_->[1])" } I18n::languages());
        return;
    }
    if ($arg =~ /^(?:template|plantilla)\b/) {
        my (undef, $code, $name) = split ' ', $rarg // '', 3;
        unless (defined $code && $code =~ /^[A-Za-z]{2,10}$/) { $status_msg = "Uso: language template CODIGO [Nombre]"; return }
        my $path = File::Spec->catfile($I18n::LANG_DIR, lc($code) . ".lang");
        eval { require File::Path; File::Path::make_path($I18n::LANG_DIR) unless -d $I18n::LANG_DIR; 1 };
        if (I18n::export_template($path, lc $code, $name // uc $code)) { $status_msg = "Plantilla de idioma creada: $path" }
        else { $status_msg = "Error al crear la plantilla de idioma: $!" }
        return;
    }
    my $code = I18n::resolve($arg);
    unless ($code) { $status_msg = "Idioma desconocido: $arg (language list)"; return }
    I18n::set_language($code);
    my $store = ($arg eq 'auto') ? 'auto' : $code;
    my ($ok, $err) = I18n::prefs_write(language => $store);
    eval { panel_rebuild() };
    my $nm = I18n::name_of($I18n::lang);
    $status_msg = $ok ? "Idioma cambiado a $nm (guardado)" : "Idioma cambiado a $nm (solo esta sesion: " . ($err // '?') . ")";
}

# Borra SOLO las preferencias guardadas por el editor (idioma) y vuelve al valor de fabrica.
# No toca el archivo de configuracion ni ningun otro ajuste.
sub cmd_reset {
    my %p = I18n::prefs_read();
    unless (grep { exists $p{$_} } @I18n::MANAGED) { $status_msg = "No hay preferencias guardadas que restablecer"; return }
    my $a = ask_input("Se borraran solo las preferencias guardadas por el editor (idioma); la configuracion y lo demas no se tocan. ¿Continuar? (s/N): ");
    unless (I18n::yes($a)) { $status_msg = "Restablecimiento cancelado"; return }
    I18n::prefs_reset();
    I18n::set_language(I18n::default_language());
    eval { panel_rebuild() };
    $status_msg = "Preferencias guardadas restablecidas (idioma: " . I18n::name_of($I18n::lang) . ")";
}

sub sort_lines {
    return if $readonly;
    my ($y1, $y2) = $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y);
    push_undo();
    my @sorted = sort { lc($a) cmp lc($b) || $a cmp $b } @lines[$y1 .. $y2];
    splice(@lines, $y1, $y2 - $y1 + 1, @sorted);
    $selecting = 0; $dirty = 1; invalidate_layout();
    $status_msg = "Lineas ordenadas";
}

sub transform_current_line {
    my ($mode) = @_;
    return if $readonly;
    push_undo();
    $lines[$cur_y] = $mode eq 'upper' ? uc($lines[$cur_y]) : lc($lines[$cur_y]);
    $dirty = 1; invalidate_layout();
    $status_msg = $mode eq 'upper' ? "Linea en mayusculas" : "Linea en minusculas";
}

# ---- Integracion del resaltado de sintaxis con la edicion ----
# Auto-cierre: devuelve 1 si manejo el caracter escrito.
sub syn_autopair_insert {
    my ($ch) = @_;
    return 0 unless Syn::enabled() && $Syn::OPT{autopair} && length($ch) == 1;
    my %closer  = ('(' => ')', '[' => ']', '{' => '}');
    my %opener  = (')' => '(', ']' => '[', '}' => '{');
    my $allowed = Syn::pair_chars();
    return 0 if index($allowed, $ch) < 0;
    my $line   = $lines[$cur_y];
    my $next   = substr($line, $cur_x, 1);
    my $prev   = $cur_x > 0 ? substr($line, $cur_x - 1, 1) : '';
    my $before = substr($line, 0, $cur_x);
    if (exists $opener{$ch}) {                     # cierre: saltar el que ya existe
        return 0 unless $next eq $ch;
        my $o = () = $before =~ /\Q$opener{$ch}\E/g;
        my $c = () = $before =~ /\Q$ch\E/g;
        if ($o > $c) { $cur_x++; return 1 }
        return 0;
    }
    return 0 if Syn::in_comment($cur_y, $cur_x);
    if (exists $closer{$ch}) {                     # apertura: insertar la pareja
        return 0 unless $next eq '' || $next =~ /[\s)\]}>,;.:]/;
        substr($lines[$cur_y], $cur_x, 0, $ch . $closer{$ch});
        $cur_x++;
        return 1;
    }
    return 0 if $prev eq '\\';                     # comillas
    my $n = () = $before =~ /(?<!\\)\Q$ch\E/g;
    if ($next eq $ch && $n % 2 == 1) { $cur_x++; return 1 }
    return 0 if $n % 2 == 1 || $prev eq $ch || $prev =~ /\w/ || $next =~ /\w/;
    substr($lines[$cur_y], $cur_x, 0, $ch . $ch);
    $cur_x++;
    return 1;
}

# Backspace entre una pareja vacia () [] {} "" '' `` borra ambos.
sub syn_autopair_backspace {
    return 0 unless Syn::enabled() && $Syn::OPT{autopair} && $cur_x > 0;
    my %c = ('(' => ')', '[' => ']', '{' => '}', '"' => '"', "'" => "'", '`' => '`');
    my $p = substr($lines[$cur_y], $cur_x - 1, 1);
    my $n = substr($lines[$cur_y], $cur_x, 1);
    return 0 unless exists $c{$p} && $c{$p} eq $n && index(Syn::pair_chars(), $p) >= 0;
    substr($lines[$cur_y], $cur_x - 1, 2, '');
    $cur_x--;
    return 1;
}

# ?El cursor esta entre {} () [] ? (Enter abre un bloque con sangria)
sub syn_between_pair {
    my ($line, $x) = @_;
    return 0 unless Syn::enabled() && $Syn::OPT{autopair} && $x > 0 && $x < length($line);
    my %c = ('(' => ')', '[' => ']', '{' => '}');
    my $p = substr($line, $x - 1, 1);
    return (exists $c{$p} && $c{$p} eq substr($line, $x, 1)) ? 1 : 0;
}

sub syn_toggle_opt {
    my ($name, $key, $arg) = @_;
    $Syn::OPT{$key} = defined $arg ? ($arg =~ /^(?:on|si)$/ ? 1 : 0) : ($Syn::OPT{$key} ? 0 : 1);
    $status_msg = "$name " . ($Syn::OPT{$key} ? "activado" : "desactivado");
}

sub syn_command {
    my ($arg) = @_;
    my $cur = $Syn::CUR_PROF ? $Syn::CUR_PROF->{name} : '-';
    if (!defined $arg) {
        $status_msg = "Sintaxis: " . ($Syn::OPT{enabled}
            ? $cur . ($Syn::OVERRIDE{$filename // ''} ? " (manual)" : " (auto)") : "desactivada")
            . " | syntax LENGUAJE, auto, on, off, list";
        return;
    }
    $arg = lc $arg;
    if ($arg eq 'list' || $arg eq 'lista') {
        $status_msg = "Lenguajes: " . join(', ', Syn::Lang::names());
    } elsif ($arg =~ /^(?:on|si)$/) {
        $Syn::OPT{enabled} = 1; Syn::reset_caches(); $status_msg = "Sintaxis activada";
    } elsif ($arg =~ /^(?:off|no)$/) {
        $Syn::OPT{enabled} = 0; $status_msg = "Sintaxis desactivada";
    } elsif ($arg eq 'auto') {
        delete $Syn::OVERRIDE{$filename // ''}; $status_msg = "Sintaxis automatica activada";
    } elsif (Syn::Lang::get($arg)) {
        $Syn::OVERRIDE{$filename // ''} = $arg; $Syn::OPT{enabled} = 1;
        $status_msg = "Sintaxis: $arg (manual) activado";
    } else {
        $status_msg = "Lenguaje desconocido: $arg (syntax list)";
    }
}

sub syn_theme_command {
    my ($arg) = @_;
    if (!defined $arg) {
        $status_msg = "Tema: $Syn::Theme::name | disponibles: " . join(', ', Syn::Theme::theme_names());
    } elsif (Syn::Theme::set_theme($arg)) {
        Syn::Render::reset_attrs(); $status_msg = "Tema $Syn::Theme::name activado";
    } else {
        $status_msg = "Tema desconocido: $arg (" . join(', ', Syn::Theme::theme_names()) . ")";
    }
}

sub match_bracket {
    if (Syn::enabled()) {      # con el lexer se ignoran los delimitadores de cadenas y comentarios
        Syn::begin_frame(\@lines, $filename, 0, $cur_y);
        my ($my, $mx, $py, $px) = Syn::find_match($cur_y, $cur_x);
        if (defined $py) {
            $cur_y = $py; $cur_x = $px; ensure_visible();
            $status_msg = "Delimitador coincidente en linea " . ($py + 1);
            return;
        }
    }
    my $line = $lines[$cur_y];
    my $pos = $cur_x > 0 && substr($line, $cur_x - 1, 1) =~ /[()\[\]{}]/ ? $cur_x - 1 : $cur_x;
    my $ch = substr($line, $pos, 1);
    return $status_msg = "Cursor no esta sobre un delimitador" unless $ch =~ /[()\[\]{}]/;
    my %pair = ('(' => ')', '[' => ']', '{' => '}', ')' => '(', ']' => '[', '}' => '{');
    my $step = $ch =~ /[([{]/ ? 1 : -1;
    my $depth = 0;
    for (my $y = $cur_y; $y >= 0 && $y <= $#lines; $y += $step) {
        my $from = $y == $cur_y ? $pos : ($step > 0 ? 0 : length($lines[$y]) - 1);
        for (my $x = $from; $x >= 0 && $x < length($lines[$y]); $x += $step) {
            my $c = substr($lines[$y], $x, 1);
            $depth++ if $c eq $ch;
            $depth-- if $c eq $pair{$ch};
            if ($depth == 0) {
                $cur_y = $y; $cur_x = $x; ensure_visible();
                $status_msg = "Delimitador coincidente en linea " . ($y + 1);
                return;
            }
        }
    }
    $status_msg = "No se encontro pareja";
}

sub comment_syntax {
    my ($ext) = $filename =~ /\.([^.\/]+)$/;
    $ext = lc($ext // '');
    return ('//', '') if $ext =~ /^(?:js|jsx|ts|tsx|java|c|h|cc|cpp|cxx|cs|go|rs|swift|kt|kts|dart|css|scss|php)$/;
    return ('--', '') if $ext =~ /^(?:sql|hs|elm|ada)$/;
    return ('<!--', ' -->') if $ext =~ /^(?:html|htm|xml|svg|xhtml)$/;
    return ('"', '') if $ext eq 'vim';
    if (Syn::enabled()) {
        my $sp = Syn::profile_for($filename, $lines[0]);
        return @{ $sp->{comment} } if $sp && $sp->{comment};
    }
    return ('#', '');
}

# Comenta o descomenta la linea actual, o todas las lineas seleccionadas,
# usando el comentario apropiado para la extension del archivo.
sub toggle_comment {
    my ($y1, $y2) = $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y);
    my ($prefix, $suffix) = comment_syntax();
    push_undo();

    my $comment_it = 1;
    for my $i ($y1 .. $y2) {
        next unless $lines[$i] =~ /\S/;
        $comment_it = ($lines[$i] !~ /^\s*\Q$prefix\E/) ? 1 : 0;
        last;
    }

    for my $i ($y1 .. $y2) {
        if ($comment_it) {
            next unless $lines[$i] =~ /\S/;  # no comentar lineas vacias
            $lines[$i] =~ /^(\s*)(.*)$/;
            $lines[$i] = "$1$prefix $2$suffix";
        } else {
            $lines[$i] =~ s/^(\s*)\Q$prefix\E ?/$1/;
            $lines[$i] =~ s/\Q$suffix\E$// if length($suffix);
        }
    }
    $dirty = 1; invalidate_layout();
    $status_msg = ($y1 == $y2 ? "Linea" : "Bloque")
        . " comentado/descomentado ($prefix)";
}

sub toggle_bookmark {
    if (exists $bookmarks{$cur_y}) {
        delete $bookmarks{$cur_y};
        $status_msg = "Marcador quitado de la linea " . ($cur_y + 1);
    } else {
        $bookmarks{$cur_y} = 1;
        $status_msg = "Marcador colocado en la linea " . ($cur_y + 1);
    }
}

sub next_bookmark {
    my @marks = sort { $a <=> $b } keys %bookmarks;
    unless (@marks) {
        $status_msg = "No hay marcadores";
        return;
    }
    my ($target) = grep { $_ > $cur_y } @marks;
    $target = $marks[0] unless defined $target;
    reveal_line($target);
    $cur_y = $target;
    $cur_x = 0 if $cur_x > length($lines[$cur_y]);
    ensure_visible();
    $status_msg = "Marcador: linea " . ($cur_y + 1);
}

sub normalize_bookmarks {
    delete $bookmarks{$_} for grep { $_ < 0 || $_ > $#lines } keys %bookmarks;
}

# Selecciona todo el documento: ancla al inicio y cursor al final.
sub select_all {
    $selecting = 1;
    ($sel_anchor_y, $sel_anchor_x) = (0, 0);
    $cur_y = $#lines;
    $cur_x = length($lines[$cur_y]);
    ensure_visible();
    $status_msg = "Todo seleccionado (" . scalar(@lines) . " lineas)";
}

sub do_copy {
    if ($selecting) {
        @clipboard_lines = selection_text();
        my ($y1, undef, $y2, undef) = selection_range();
        $clipboard_text = join("\n", @clipboard_lines);
        $clipboard_is_line = 0;
        $selecting = 0;
        $status_msg = ($y1 == $y2) ? "Seleccion copiada" : "Copiadas " . ($y2 - $y1 + 1) . " lineas";
    } else {
        @clipboard_lines = ($lines[$cur_y], "");
        $clipboard_text = $lines[$cur_y] . "\n";
        $clipboard_is_line = 1;
        $status_msg = "Linea copiada";
    }
    my $clipboard_backend = write_system_clipboard();
    $status_msg .= defined($clipboard_backend)
        ? " (portapapeles del sistema: $clipboard_backend)"
        : " (copia interna lista; no se pudo acceder al portapapeles del sistema)";
}

sub clipboard_programs {
    my @programs;
    push @programs, ['wl-copy'] if $ENV{WAYLAND_DISPLAY};
    if ($ENV{DISPLAY}) {
        push @programs, ['xclip', '-selection', 'clipboard'];
        push @programs, ['xsel', '--clipboard', '--input'];
    }
    return @programs;
}

sub write_system_clipboard {
    return unless length($clipboard_text);
    my $bytes = encode('UTF-8', $clipboard_text);
    for my $program (clipboard_programs()) {
        my $ok = eval {
            open my $pipe, '|-', @$program or die;
            binmode($pipe);
            local $SIG{PIPE} = 'IGNORE';
            my $written = print {$pipe} $bytes;
            my $closed = close $pipe;
            $written && $closed;
        };
        return $program->[0] if $ok;
    }
    return;
}

sub import_system_clipboard {
    my ($quiet) = @_;
    my $raw = '';
    my @readers;
    push @readers, ['wl-paste', '--no-newline'] if $ENV{WAYLAND_DISPLAY};
    if ($ENV{DISPLAY}) {
        push @readers, ['xclip', '-selection', 'clipboard', '-o'];
        push @readers, ['xsel', '--clipboard', '--output'];
    }
    for my $program (@readers) {
        my $ok = eval {
            open my $pipe, '-|', @$program or die;
            binmode($pipe);
            local $/;
            $raw = <$pipe> // '';
            close $pipe;
        };
        last if $ok && length($raw);
    }
    unless (length($raw)) {
        $status_msg = "No se pudo leer el portapapeles del sistema (instala wl-clipboard, xclip o xsel)"
            unless $quiet;
        return 0;
    }
    $clipboard_text = decode('UTF-8', $raw, FB_DEFAULT);
    @clipboard_lines = split /\n/, $clipboard_text, -1;
    $clipboard_is_line = 0;
    $status_msg = "Portapapeles del sistema importado" unless $quiet;
    return 1;
}
sub do_cut {
    if ($selecting) {
        @clipboard_lines = selection_text();
        my ($y1, undef, $y2, undef) = selection_range();
        $clipboard_text = join("\n", @clipboard_lines);
        $clipboard_is_line = 0;
        push_undo();
        delete_selection();
        $selecting = 0;
        $dirty = 1; invalidate_layout();
        $status_msg = ($y1 == $y2) ? "Seleccion cortada" : "Cortadas " . ($y2 - $y1 + 1) . " lineas";
    } else {
        push_undo();
        @clipboard_lines = ($lines[$cur_y], "");
        $clipboard_text = $lines[$cur_y] . "\n";
        $clipboard_is_line = 1;
        if (@lines > 1) {
            splice(@lines, $cur_y, 1);
            $cur_y = $#lines if $cur_y > $#lines;
        } else {
            $lines[0] = "";
        }
        $cur_x = 0;
        $dirty = 1; invalidate_layout();
        $status_msg = "Linea cortada";
    }
    my $clipboard_backend = write_system_clipboard();
    $status_msg .= defined($clipboard_backend)
        ? " (portapapeles del sistema: $clipboard_backend)"
        : " (copia interna lista; no se pudo acceder al portapapeles del sistema)";
}

sub insert_pasted_text {
    my ($text) = @_;
    return unless defined($text) && length($text);
    push_undo();
    if ($selecting) { delete_selection(); $selecting = 0; }
    my $before = substr($lines[$cur_y], 0, $cur_x);
    my $after  = substr($lines[$cur_y], $cur_x);
    $text =~ s/\r\n?/\n/g;
    if ($text !~ /\n/) {
        $lines[$cur_y] = $before . $text . $after;
        $cur_x += length($text);
    } else {
        my @parts = split /\n/, $text, -1;
        my $first  = $before . shift @parts;
        my $last   = pop @parts;
        $last = '' unless defined $last;
        $last .= $after;
        splice(@lines, $cur_y, 1, $first, @parts, $last);
        $cur_y += scalar(@parts) + 1;
        $cur_x = length($last) - length($after);
    }
    $dirty = 1; invalidate_layout();
    $status_msg = "Pegado";
    ensure_visible();
}

sub do_paste {
    # Ctrl+U también importa lo copiado en otra aplicación. Si el portapapeles
    # del sistema no está disponible, se conserva y usa la copia interna.
    import_system_clipboard(1);
    return unless length($clipboard_text);
    insert_pasted_text($clipboard_text);
}

sub nearest_indent {
    my ($start, $step) = @_;
    my $i = $start;
    while ($i >= 0 && $i <= $#lines) {
        if ($lines[$i] =~ /\S/) {
            $lines[$i] =~ /^(\s*)/;
            return visual_width($1);
        }
        $i += $step;
    }
    return undef;
}

# --- Guias de sangria por tipo de archivo --------------------------------
# Que archivos llevan guias se decide por su nombre. Orden de las reglas:
#   1. guides_on (configuracion)     -> con guias; gana a todo lo demas
#   2. guides_off (configuracion)    -> sin guias
#   3. lista interna de texto corriente (guides_defaults = yes)
#   4. documento sin nombre          -> guides_unnamed (por defecto sin guias)
#   5. cualquier otro                -> indent_guides (por defecto con guias)
# Ctrl+B (o "guides on|off|auto" en la paleta) cambia el archivo actual a mano.
# Cada elemento de una lista puede ser:
#   .ext         extension o final del nombre (.log, .tar.gz, o un oculto como .bashrc)
#   NOMBRE       nombre exacto, tambien con extension de texto (README, README.md, LICENSE.txt)
#   *.log.* ?x   patron con * y ? sobre el nombre del archivo
# Sin distinguir mayusculas.
my @GUIDES_PLAIN_DEFAULT = (
    qw(.txt .text .log .out .csv .tsv .md .markdown .rst .adoc .org .nfo .srt .lst),
    '*.log.*',                                          # registros rotados: access.log.1, error.log.2.gz
    qw(README LICENSE LICENCE COPYING COPYRIGHT AUTHORS CHANGELOG CHANGES NEWS TODO INSTALL
       NOTICE CONTRIBUTORS CONTRIBUTING THANKS HACKING MAINTAINERS CREDITS PATENTS VERSION SECURITY),
);
my %guides_re_cache;
my %guides_cache;

sub guides_entry_matches {
    my ($base, $entry) = @_;                            # ambos en minusculas
    return 0 unless length $entry;
    if ($entry =~ /[*?]/) {
        my $re = $guides_re_cache{$entry} //= do {
            my $q = quotemeta($entry);
            $q =~ s/\\\*/.*/g;
            $q =~ s/\\\?/./g;
            qr/^$q$/s;
        };
        return $base =~ $re ? 1 : 0;
    }
    if (substr($entry, 0, 1) eq '.') {                  # extension o sufijo
        return (length($base) >= length($entry) && substr($base, -length($entry)) eq $entry) ? 1 : 0;
    }
    return 1 if $base eq $entry;                        # nombre exacto
    return $base =~ /^\Q$entry\E\.(?:txt|text|md|markdown|rst|adoc|org|nfo)$/ ? 1 : 0;   # README.md, LICENSE.txt
}

# Devuelve (1|0, motivo) segun las reglas, sin contar lo puesto a mano.
sub guides_rule {
    my ($path) = @_;
    $path = '' unless defined $path;
    return @{ $guides_cache{$path} } if $guides_cache{$path};
    my @result;
    if (!length $path) {
        @result = ($guides_unnamed ? 1 : 0, 'documento sin nombre (guides_unnamed)');
    } else {
        my $base = lc basename($path);
        my $hit;
        for my $e (@guides_on)  { if (guides_entry_matches($base, lc $e)) { $hit = [1, "regla $e (guides_on)"]; last; } }
        if (!$hit) {
            for my $e (@guides_off) { if (guides_entry_matches($base, lc $e)) { $hit = [0, "regla $e (guides_off)"]; last; } }
        }
        if (!$hit && $guides_defaults) {
            for my $e (@GUIDES_PLAIN_DEFAULT) {
                if (guides_entry_matches($base, lc $e)) { $hit = [0, "texto corriente $e (lista interna)"]; last; }
            }
        }
        @result = $hit ? @$hit
                : $show_indent_guides ? (1, 'sin regla (guias por defecto)')
                :                       (0, 'sin regla (indent_guides = no)');
    }
    $guides_cache{$path} = [@result];
    return @result;
}

# ¿Se dibujan las guias en el archivo actual?
sub guides_active {
    return $guides_override{$filename} ? 1 : 0 if exists $guides_override{$filename};
    return (guides_rule($filename))[0];
}

# Texto de estado: si hay guias en el archivo actual y por que.
sub guides_status {
    my ($on, $reason) = guides_rule($filename);
    if (exists $guides_override{$filename}) {
        my $manual = $guides_override{$filename} ? 'activadas' : 'desactivadas';
        return "Guias de sangria $manual a mano en este archivo (la regla diria: "
            . ($on ? 'activadas' : 'desactivadas') . ", $reason)";
    }
    return "Guias de sangria " . ($on ? 'activadas' : 'desactivadas') . ": $reason";
}

# Cuantas columnas de guias mostrar en esta fila: su propia sangria si
# tiene contenido, o el minimo entre la sangria de la linea no vacia
# anterior y la siguiente si es una linea en blanco (asi las guias
# atraviesan los huecos en blanco de un bloque en vez de cortarse).
sub effective_indent {
    my ($row) = @_;
    my $line = $lines[$row];
    if ($line =~ /\S/) {
        $line =~ /^(\s*)/;
        return visual_width($1);
    }
    my $before = nearest_indent($row - 1, -1);
    my $after  = nearest_indent($row + 1, 1);
    return 0 unless defined($before) || defined($after);
    return $before unless defined $after;
    return $after unless defined $before;
    return $before < $after ? $before : $after;
}

# Rango de lineas sobre el que actuan las operaciones por bloque:
# las de la seleccion si hay una, o solo la linea actual.
sub sel_rows {
    return $selecting ? (selection_range())[0, 2] : ($cur_y, $cur_y);
}

sub go_top {
    $cur_y = 0;
    $cur_x = 0;
    ensure_visible();
}

sub go_end {
    $cur_y = $#lines;
    $cur_x = length($lines[$cur_y]);
    ensure_visible();
}

# Borra la linea actual, o todas las lineas de la seleccion.
sub delete_lines {
    my ($y1, $y2) = sel_rows();
    push_undo();
    my $n = $y2 - $y1 + 1;
    if ($n >= @lines) {
        @lines = ("");
        $cur_y = 0;
    } else {
        splice(@lines, $y1, $n);
        $cur_y = $y1;
        $cur_y = $#lines if $cur_y > $#lines;
    }
    $cur_x = 0;
    $selecting = 0;
    $dirty = 1; invalidate_layout();
    ensure_visible();
    $status_msg = $n == 1 ? "Linea borrada" : "$n lineas borradas";
}

# Mueve la linea actual (o el bloque seleccionado) una fila arriba
# ($dir = -1) o abajo ($dir = 1), llevandose el cursor y la seleccion.
sub move_lines {
    my ($dir) = @_;
    my ($y1, $y2) = sel_rows();
    return if $dir < 0 && $y1 == 0;
    return if $dir > 0 && $y2 == $#lines;
    push_undo();
    if ($dir < 0) {
        my ($moved) = splice(@lines, $y1 - 1, 1);
        splice(@lines, $y2, 0, $moved);
    } else {
        my ($moved) = splice(@lines, $y2 + 1, 1);
        splice(@lines, $y1, 0, $moved);
    }
    $cur_y += $dir;
    $sel_anchor_y += $dir if $selecting;
    $dirty = 1; invalidate_layout();
    ensure_visible();
}

# Indenta ($dir = 1) o desindenta ($dir = -1) la linea actual o el
# bloque seleccionado, ajustando el cursor y el ancla de la seleccion.
sub shift_indent {
    my ($dir) = @_;
    my ($y1, $y2) = sel_rows();
    push_undo();
    my $changed = 0;
    my $unit = qr/^( {1,$indent_width}|\t)/;
    for my $i ($y1 .. $y2) {
        my $delta = 0;
        if ($dir > 0) {
            next unless $lines[$i] =~ /\S/;
            $lines[$i] = (" " x $indent_width) . $lines[$i];
            $delta = $indent_width;
        } elsif ($lines[$i] =~ $unit) {
            my $rm = length($1);
            substr($lines[$i], 0, $rm, '');
            $delta = -$rm;
        }
        next unless $delta;
        $changed = 1;
        if ($i == $cur_y) {
            $cur_x += $delta;
            $cur_x = 0 if $cur_x < 0;
        }
        if ($selecting && $i == $sel_anchor_y) {
            $sel_anchor_x += $delta;
            $sel_anchor_x = 0 if $sel_anchor_x < 0;
        }
    }
    if (!$changed) {
        discard_last_undo();
        $status_msg = "Nada que " . ($dir > 0 ? "indentar" : "desindentar");
        return;
    }
    $dirty = 1; invalidate_layout();
    $status_msg = ($y1 == $y2) ? "Linea " : "Bloque ";
    $status_msg .= ($dir > 0) ? "indentado" : "desindentado";
}

# Quita los espacios/tabs sobrantes al final de todas las lineas.
sub trim_trailing {
    push_undo();
    my $count = 0;
    for my $l (@lines) {
        $count++ if $l =~ s/[ \t]+$//;
    }
    if (!$count) {
        discard_last_undo();
        $status_msg = "No hay espacios al final de las lineas";
        return;
    }
    clamp_cursor();
    $dirty = 1; invalidate_layout();
    $status_msg = "Espacios finales quitados en $count linea" . ($count == 1 ? "" : "s");
}

# Estadisticas del documento (y de la seleccion, si hay una).
sub show_stats {
    my ($words, $chars) = (0, 0);
    for my $l (@lines) {
        my $tmp = $l;
        $words++ while $tmp =~ /\S+/g;
        $chars += length($l) + 1;   # +1 por el salto de linea
    }
    $status_msg = sprintf("Lineas: %d | Palabras: %d | Caracteres: %d",
        scalar(@lines), $words, $chars);
    if ($selecting) {
        my $sel = join("\n", selection_text());
        $status_msg .= " | Seleccion: " . length($sel) . " car.";
    }
}

# Busca hacia atras la coincidencia anterior de $search_term.
sub find_prev {
    return 0 unless length($search_term) && @lines;
    my $n = scalar(@lines);
    for my $offset (0 .. $n) {
        my $row  = ($cur_y - $offset) % $n;
        my $line = $lines[$row];
        my $idx;
        if ($search_is_regex) {
            while ($line =~ /$search_regex/g) {
                my $candidate = $-[0];
                last if $candidate >= $cur_x && $offset == 0;
                $idx = $candidate if $offset > 0 || $candidate < $cur_x;
            }
            next if !defined($idx);
        } elsif ($offset == 0) {
            next if $cur_x == 0;
            $idx = rindex($line, $search_term, $cur_x - 1);
        } else {
            $idx = rindex($line, $search_term);
        }
        if ($idx >= 0) {
            $cur_y = $row;
            $cur_x = $idx;
            ensure_visible();
            $status_msg = "Encontrado en linea " . ($cur_y + 1);
            return 1;
        }
    }
    $status_msg = "\"$search_term\" no encontrado";
    return 0;
}

# --- Panel de archivos ------------------------------------------------
# Arbol de carpetas a la izquierda. Solo usa modulos del nucleo de Perl.
# Las carpetas se leen al desplegarlas. Los enlaces simbolicos a carpetas no
# se despliegan (se entra en ellos como nueva raiz) para evitar ciclos.
# Dos modos: 'tree' (arbol) y 'search' (resultados de una busqueda por nombre).

my %PANEL_SKIP_DIRS = map { $_ => 1 } qw(.git .svn .hg node_modules __pycache__ .cache .npm .cargo .rustup .gradle .m2 .venv);
my %PANEL_SORT_LABEL = (name => 'nombre', date => 'fecha', size => 'tamaño');

sub panel_canon {
    my ($p) = @_;
    return '' unless defined($p) && length($p);
    return File::Spec->canonpath(File::Spec->rel2abs($p));
}

# Ruta real (sin enlaces) para decidir si un archivo ya esta abierto.
sub panel_norm_path {
    my ($p) = @_;
    my $abs = panel_canon($p);
    return '' unless length $abs;
    my $real = eval { Cwd::abs_path($abs) };
    return (defined($real) && length($real)) ? $real : $abs;
}

# Nombre real (caracteres) de una entrada del disco, sin caracteres de control.
sub panel_true_name {
    my ($raw) = @_;
    my $name = decode('UTF-8', $raw, FB_DEFAULT);
    $name =~ s/\p{Cc}/?/g;      # nombres con caracteres de control no rompen la pantalla
    return $name;
}

# Nombre listo para mostrar en pantalla (puede perder tildes en pantallas ASCII).
sub panel_display_name {
    return panel_show(panel_true_name(@_));
}

# Color del panel (0 cian, 1 amarillo, 2 verde, 3 magenta, 4 azul, 5 rojo).
# Devuelve 0 si la terminal no admite colores.
sub panel_color {
    my ($idx) = @_;
    return 0 unless $indent_colors_enabled && defined $indent_color_pairs[$idx];
    return COLOR_PAIR($indent_color_pairs[$idx]);
}

sub panel_width {
    return 0 unless $panel_open;
    return 0 if $max_x < 70;    # con menos columnas el texto quedaria inutilizable
    my $w = $panel_width_pref;
    unless ($w) {
        $w = int($max_x / 3);
        $w = 32 if $w > 32;
    }
    my $max = int($max_x / 2);  # el texto conserva al menos la mitad de la pantalla
    $w = $max if $w > $max;
    $w = 20 if $w < 20;
    return $w;
}

sub panel_list_height {
    my $h = text_view_height() - 1;     # la fila 0 es el titulo
    return $h > 0 ? $h : 1;
}

sub panel_clamp {
    my $n = scalar @panel_nodes;
    $panel_sel = $n - 1 if $panel_sel > $n - 1;
    $panel_sel = 0 if $panel_sel < 0;
    my $h = panel_list_height();
    $panel_scroll = $panel_sel if $panel_sel < $panel_scroll;
    $panel_scroll = $panel_sel - $h + 1 if $panel_sel >= $panel_scroll + $h;
    my $max = $n - $h;
    $max = 0 if $max < 0;
    $panel_scroll = $max if $panel_scroll > $max;
    $panel_scroll = 0 if $panel_scroll < 0;
}

# Tamaño corto de 4 caracteres como maximo: 999B 1.5K 340K 12M.
sub panel_fmt_size {
    my ($b) = @_;
    return '' unless defined $b;
    return sprintf('%dB', $b) if $b < 1000;
    my @units = ('K', 'M', 'G', 'T');
    my $v = $b / 1024;
    my $i = 0;
    while ($v >= 999.5 && $i < $#units) { $v /= 1024; $i++; }
    return $v < 9.95 ? sprintf('%.1f%s', $v, $units[$i]) : sprintf('%.0f%s', $v, $units[$i]);
}

# Fecha corta: HH:MM si es de hoy, dd/mm si es de este año, aaaa si es mas antigua.
sub panel_fmt_date {
    my ($t) = @_;
    return '' unless defined $t;
    my @now = localtime(time);
    my @f = localtime($t);
    return sprintf('%02d:%02d', $f[2], $f[1]) if $now[5] == $f[5] && $now[7] == $f[7];
    return sprintf('%02d/%02d', $f[3], $f[4] + 1) if $now[5] == $f[5];
    return sprintf('%04d', $f[5] + 1900);
}

# Ajusta un texto a un ancho exacto: lo recorta con "…" (conservando el
# inicio o el final) y lo rellena con espacios.
sub panel_fit {
    my ($text, $width, $keep) = @_;
    $width = 1 if $width < 1;
    my $w = visual_width($text);
    if ($w > $width) {
        if (($keep // 'head') eq 'tail') {
            $text = $PG{ell} . visual_slice($text, $w - ($width - 1), $width - 1);
        } else {
            $text = visual_slice($text, 0, $width - 1) . $PG{ell};
        }
        $w = visual_width($text);
    }
    $text .= ' ' x ($width - $w) if $w < $width;
    return $text;
}

# Devuelve (\@entradas, '', $omitidas) o (undef, $mensaje_de_error, 0).
sub panel_read_dir {
    my ($dir) = @_;
    my $dh;
    opendir($dh, $dir) or return (undef, "$!", 0);
    my @names = grep { $_ ne '.' && $_ ne '..' } readdir($dh);
    closedir($dh);
    @names = grep { substr($_, 0, 1) ne '.' } @names unless $panel_show_hidden;
    @names = sort @names;
    my $extra = 0;
    if (@names > $PANEL_MAX_ENTRIES) {
        $extra = @names - $PANEL_MAX_ENTRIES;
        splice(@names, $PANEL_MAX_ENTRIES);
    }
    my @entries;
    for my $raw (@names) {
        my $path = File::Spec->catfile($dir, $raw);
        my @st = lstat($path) or next;          # desaparecio mientras se leia
        my $kind;
        if (-l _)    { $kind = -d $path ? 'dirlink' : (-f $path ? 'file' : 'other'); }
        elsif (-d _) { $kind = 'dir'; }
        elsif (-f _) { $kind = 'file'; }
        else         { $kind = 'other'; }       # sockets, FIFO, dispositivos, enlaces rotos
        my $name = panel_true_name($raw);
        push @entries, {
            name => $name, path => $path, kind => $kind,
            rank => ($kind =~ /^dir/ ? 0 : 1), key => lc($name),
            size => $st[7], mtime => $st[9],
        };
    }
    my $mode = $panel_sort;
    @entries = sort {
        my $c = $a->{rank} <=> $b->{rank};          # carpetas primero
        if (!$c && $a->{rank}) {                    # entre archivos: segun el orden elegido
            $c = $b->{mtime} <=> $a->{mtime} if $mode eq 'date';
            $c = $b->{size}  <=> $a->{size}  if $mode eq 'size';
        }
        $c || $a->{key} cmp $b->{key} || $a->{name} cmp $b->{name};
    } @entries;
    return (\@entries, '', $extra);
}

sub panel_msg_node {
    my ($text, $depth, $prefix) = @_;
    return { path => '', name => $text, depth => $depth // 0, kind => 'msg', last => 1, prefix => $prefix // '' };
}

sub panel_walk {
    my ($dir, $depth, $prefix) = @_;
    my ($entries, $err, $extra) = panel_read_dir($dir);
    if (!$entries) {
        push @panel_nodes, panel_msg_node(I18n::t("[error: $err]"), $depth, $prefix);
        return;
    }
    push @panel_nodes, panel_msg_node(I18n::t('(vacía)'), $depth, $prefix) unless @$entries || $extra;
    for my $i (0 .. $#$entries) {
        return if @panel_nodes >= $PANEL_MAX_ROWS;
        my $e = $entries->[$i];
        my $last = ($i == $#$entries && !$extra) ? 1 : 0;
        my $open = ($e->{kind} eq 'dir' && $panel_expanded{ $e->{path} }) ? 1 : 0;
        push @panel_nodes, { %$e, depth => $depth, expanded => $open, last => $last, prefix => $prefix };
        panel_walk($e->{path}, $depth + 1, ($depth == 0 ? '' : $prefix . ($last ? '  ' : $PG{vert})))
            if $open;
    }
    push @panel_nodes, panel_msg_node(I18n::t("... (+$extra más)"), $depth, $prefix) if $extra;
}

# --- Busqueda ----------------------------------------------------------
# El disco se recorre UNA vez por busqueda (indice en memoria, en anchura, sin
# seguir enlaces y con topes); cada tecla solo filtra ese indice. Dos tipos:
# por nombre (en vivo) y por contenido (al pulsar Enter, con limites de tamaño y tiempo).

# Minusculas y sin tildes, conservando la cantidad de caracteres (para resaltar).
sub panel_fold_lc {
    my ($s) = @_;
    return lc($s) unless $s =~ /[^\x00-\x7F]/;
    my $out = '';
    for my $ch (split //, $s) {
        if (ord($ch) < 128) { $out .= $ch; next; }
        my $f = panel_ascii($ch);
        $out .= (length($f) <= 1) ? $f : '?';
    }
    return lc $out;
}

# ¿La busqueda incluye archivos y carpetas ocultos (los que empiezan por punto)?
# search_hidden: yes (siempre), no (nunca) o follow (segun la tecla . del panel).
sub panel_search_includes_hidden {
    return 1 if $panel_search_hidden eq 'yes';
    return 0 if $panel_search_hidden eq 'no';
    return $panel_show_hidden ? 1 : 0;
}

sub panel_build_index {
    @panel_index = ();
    $panel_index_partial = 0;
    my $with_hidden = panel_search_includes_hidden();
    $panel_index_key = "$panel_root|" . ($with_hidden ? 1 : 0);
    my @queue = ([$panel_root, '', '', 0]);         # [ruta, ruta relativa, ruta relativa plegada, profundidad]
    my $visited = 0;
    OUTER: while (my $item = shift @queue) {
        my ($dir, $rel, $lrel, $depth) = @$item;
        my $dh;
        opendir($dh, $dir) or next;
        my @names = sort grep { $_ ne '.' && $_ ne '..' } readdir($dh);
        closedir($dh);
        for my $raw (@names) {
            next if !$with_hidden && substr($raw, 0, 1) eq '.';
            if (++$visited > $PANEL_SEARCH_VISIT) { $panel_index_partial = 1; last OUTER; }
            my $path = File::Spec->catfile($dir, $raw);
            my @st = lstat($path) or next;
            my $kind;
            if (-l _)    { $kind = -d $path ? 'dirlink' : (-f $path ? 'file' : 'other'); }
            elsif (-d _) { $kind = 'dir'; }
            elsif (-f _) { $kind = 'file'; }
            else         { $kind = 'other'; }
            my $name = panel_true_name($raw);
            my $lname = panel_fold_lc($name);
            my $relname = length($rel) ? "$rel/$name" : $name;
            my $lrelname = length($lrel) ? "$lrel/$lname" : $lname;
            push @panel_index, {
                name => $name, lname => $lname, path => $path, kind => $kind,
                rel => $relname, lrel => $lrelname, dirpart => $rel, depth => $depth,
                size => $st[7], mtime => $st[9],
            };
            push @queue, [$path, $relname, $lrelname, $depth + 1]
                if $kind eq 'dir' && !$PANEL_SKIP_DIRS{$raw} && $depth < 12;
        }
    }
}

sub panel_ensure_index {
    panel_build_index() unless $panel_index_key eq "$panel_root|" . (panel_search_includes_hidden() ? 1 : 0);
}

# Palabras de la consulta: texto plano, comodines (* ?) o con carpeta (a/b).
sub panel_parse_query {
    my ($q) = @_;
    my @tokens;
    for my $w (grep { length } split /\s+/, $q // '') {
        my $f = panel_fold_lc($w);
        my %t = (f => $f, path => ($f =~ m{/} ? 1 : 0));
        if ($f =~ /[*?]/) {
            my $re = quotemeta($f);
            $re =~ s/\\\*/.*/g;
            $re =~ s/\\\?/./g;
            $t{re} = qr/^$re$/;
        }
        push @tokens, \%t;
    }
    return @tokens;
}

# ¿$needle aparece en orden (no necesariamente seguido) dentro de $hay?
sub panel_subseq {
    my ($hay, $needle) = @_;
    my $pos = 0;
    for my $c (split //, $needle) {
        $pos = index($hay, $c, $pos);
        return 0 if $pos < 0;
        $pos++;
    }
    return 1;
}

# Puntaje de una palabra para una entrada (undef si no coincide).
sub panel_score_token {
    my ($e, $t) = @_;
    my $f = $t->{f};
    return undef unless length $f;
    my $ln = $e->{lname};
    if ($t->{re}) {
        return ($t->{path} ? $e->{lrel} : $ln) =~ $t->{re} ? 30 : undef;
    }
    if ($t->{path}) {
        my $i = index($e->{lrel}, $f);
        return undef if $i < 0;
        return ($i + length($f) == length($e->{lrel})) ? 25 : 12;
    }
    return 100 if $ln eq $f;
    my $i = index($ln, $f);
    return 60 if $i == 0;
    if ($i > 0) {
        return substr($ln, $i - 1, 1) =~ /[^a-z0-9]/ ? 40 : 20;     # inicio de palabra vale mas
    }
    return 5 if index($e->{lrel}, $f) >= 0;                        # solo coincide en la carpeta
    return 2 if length($f) >= 3 && panel_subseq($ln, $f);          # coincidencia difusa
    return undef;
}

# Rangos [inicio, largo] (en caracteres del nombre) que coinciden con la consulta.
sub panel_match_spans {
    my ($fname) = @_;
    my @sp;
    for my $t (@panel_tokens) {
        next if $t->{re} || $t->{path} || !length $t->{f};
        my $i = index($fname, $t->{f});
        push @sp, [$i, length $t->{f}] if $i >= 0;
    }
    @sp = sort { $a->[0] <=> $b->[0] } @sp;
    my @merged;
    for my $s (@sp) {
        if (@merged && $s->[0] <= $merged[-1][0] + $merged[-1][1]) {
            my $end = $s->[0] + $s->[1];
            $merged[-1][1] = $end - $merged[-1][0] if $end > $merged[-1][0] + $merged[-1][1];
        } else {
            push @merged, [@$s];
        }
    }
    return @merged;
}

sub panel_result_node {
    my ($e, %extra) = @_;
    return {
        name => $e->{name}, lname => $e->{lname}, path => $e->{path}, kind => $e->{kind},
        depth => 0, last => 1, prefix => '', size => $e->{size}, mtime => $e->{mtime},
        dirpart => $e->{dirpart}, %extra,
    };
}

sub panel_name_search {
    my ($query) = @_;
    panel_ensure_index();
    @panel_tokens = panel_parse_query($query);
    @panel_nodes = ();
    unless (@panel_tokens) {
        push @panel_nodes, panel_msg_node(I18n::t('(escribe para buscar)'));
        return;
    }
    my @hits;
    ENTRY: for my $e (@panel_index) {
        my $score = 0;
        for my $t (@panel_tokens) {
            my $s = panel_score_token($e, $t);
            next ENTRY unless defined $s;
            $score += $s;
        }
        $score -= $e->{depth} * 0.3 + length($e->{lname}) * 0.01;   # mas cerca y mas corto, mejor
        push @hits, [$score, $e];
    }
    @hits = sort { $b->[0] <=> $a->[0] || $a->[1]{lrel} cmp $b->[1]{lrel} } @hits;
    my $more = @hits > $PANEL_SEARCH_MAX ? @hits - $PANEL_SEARCH_MAX : 0;
    splice(@hits, $PANEL_SEARCH_MAX) if $more;
    push @panel_nodes, panel_result_node($_->[1]) for @hits;
    push @panel_nodes, panel_msg_node(I18n::t('(sin resultados)')) unless @panel_nodes;
    push @panel_nodes, panel_msg_node(I18n::t("... (+$more más: afina la búsqueda)")) if $more;
    push @panel_nodes, panel_msg_node(I18n::t('... (índice parcial)')) if $panel_index_partial;
}

# Busqueda dentro de los archivos de texto del indice (todas las palabras en la misma linea).
sub panel_text_search {
    my ($query) = @_;
    panel_ensure_index();
    my @words = grep { length } map { panel_fold_lc($_) } split /\s+/, $query // '';
    @panel_tokens = ();
    @panel_nodes = ();
    unless (@words) {
        push @panel_nodes, panel_msg_node(I18n::t('(escribe y pulsa Enter)'));
        return;
    }
    my $deadline = time + $PANEL_TEXT_SECONDS;
    my ($files, $bytes, $found, $partial) = (0, 0, 0, 0);
    FILE: for my $e (@panel_index) {
        next unless $e->{kind} eq 'file';
        next if !$e->{size} || $e->{size} > $PANEL_TEXT_MAX_FILE;
        if ($files >= $PANEL_TEXT_MAX_FILES || $bytes > $PANEL_TEXT_MAX_BYTES || time > $deadline) {
            $partial = 1;
            last FILE;
        }
        open my $fh, '<:raw', $e->{path} or next;
        my $buf = do { local $/; <$fh> };
        close $fh;
        next unless defined $buf;
        $files++;
        $bytes += length $buf;
        next if index($buf, "\0") >= 0;                 # binario
        utf8::decode($buf);                             # si no es UTF-8 valido se queda en bytes
        my ($lineno, $per_file) = (0, 0);
        for my $line (split /\n/, $buf) {
            $lineno++;
            my $lf = $line =~ /[^\x00-\x7F]/ ? panel_fold_lc($line) : lc($line);
            my $all = 1;
            for my $w (@words) { if (index($lf, $w) < 0) { $all = 0; last; } }
            next unless $all;
            (my $snip = $line) =~ s/^\s+//;
            $snip =~ s/\p{Cc}/ /g;
            push @panel_nodes, panel_result_node($e,
                name => "$e->{name}:$lineno", line => $lineno, snippet => substr($snip, 0, 200));
            if (++$found >= $PANEL_SEARCH_MAX) { $partial = 1; last FILE; }
            last if ++$per_file >= $PANEL_TEXT_PER_FILE;
        }
    }
    push @panel_nodes, panel_msg_node(I18n::t('(sin resultados)')) unless @panel_nodes;
    push @panel_nodes, panel_msg_node(I18n::t('... (búsqueda parcial)')) if $partial;
}

# Rehace los resultados segun el tipo de busqueda actual (el indice ya esta construido).
sub panel_search_apply {
    if ($panel_search_kind eq 'text') {
        if (length $panel_text_done) { panel_text_search($panel_text_done); }
        else { @panel_nodes = (panel_msg_node(I18n::t('(escribe y pulsa Enter)'))); }
    } else {
        panel_name_search($panel_query);
    }
}

# Reconstruye la lista visible. $want: ruta a dejar seleccionada (si no se
# indica, se conserva la seleccion actual; '' = no tocar la seleccion).
sub panel_rebuild {
    my ($want) = @_;
    if (!defined($want) && $panel_nodes[$panel_sel]) {
        $want = $panel_nodes[$panel_sel]{path};
    }
    if ($panel_mode eq 'search') {
        panel_search_apply();
    } else {
        @panel_nodes = ();
        panel_walk($panel_root, 0, '');
    }
    if (defined($want) && length($want)) {
        for my $i (0 .. $#panel_nodes) {
            if ($panel_nodes[$i]{path} eq $want) { $panel_sel = $i; last; }
        }
    }
    panel_clamp();
}

sub panel_init_root {
    return if length $panel_root;
    my $start = length($filename)
        ? File::Basename::dirname(File::Spec->rel2abs($filename))
        : File::Spec->rel2abs('.');
    $start = File::Spec->rel2abs('.') unless -d $start;
    $start = '/' unless -d $start;
    $panel_root = File::Spec->canonpath($start);
}

sub panel_set_root {
    my ($dir, $select) = @_;
    unless (-d $dir && -r $dir && -x $dir) {
        $status_msg = "Error: sin permiso para entrar en " . panel_display_name($dir);
        return;
    }
    $panel_root = panel_canon($dir);
    $panel_mode = 'tree';
    %panel_expanded = ();
    ($panel_sel, $panel_scroll) = (0, 0);
    panel_rebuild($select);
}

sub panel_go_up {
    my $parent = File::Basename::dirname($panel_root);
    if ($parent eq $panel_root) {
        $status_msg = "Ya estas en la raiz del sistema";
        return;
    }
    panel_set_root($parent, $panel_root);
}

sub panel_toggle_dir {
    my ($n) = @_;
    my $p = $n->{path};
    if ($panel_expanded{$p}) {
        delete $panel_expanded{$p};
    } else {
        unless (-r $p && -x $p) {
            $status_msg = "Error: sin permiso para abrir la carpeta " . panel_show($n->{name});
            return;
        }
        $panel_expanded{$p} = 1;
    }
    panel_rebuild($p);
}

# Revisa los primeros bytes: 'binary' (contiene NUL), 'encoding' (no es
# UTF-8 valido; al guardar se reemplazarian bytes) o undef.
sub panel_inspect_file {
    my ($path) = @_;
    open my $fh, '<:raw', $path or return undef;
    my $buf = '';
    my $got = read($fh, $buf, 8192);
    close $fh;
    return undef unless $got;
    return 'binary' if index($buf, "\0") >= 0;
    my $probe = $buf;
    decode('UTF-8', $probe, Encode::FB_QUIET());    # lo no valido queda en $probe
    return 'encoding' if length($probe) > 3;        # hasta 3 bytes: caracter cortado en el limite
    return undef;
}

sub panel_open_file {
    my ($path) = @_;
    my $name = panel_display_name(File::Basename::basename($path));
    my $target = panel_norm_path($path);

    # Ya abierto: cambiar a esa pestana en vez de duplicarla.
    if (length($filename) && panel_norm_path($filename) eq $target) {
        $panel_focus = 0;
        $status_msg = "Ya esta abierto: $name";
        return;
    }
    for my $i (0 .. $#tabs) {
        next if $i == $tab_index;
        my $t = $tabs[$i] or next;
        next unless length($t->{filename} // '');
        if (panel_norm_path($t->{filename}) eq $target) {
            goto_tab($i);
            $panel_focus = 0;
            return;
        }
    }

    # Comprobaciones previas: nada de esto debe bloquear o tumbar el editor.
    unless (-f $path) { $status_msg = "Error: no es un archivo regular: $name"; return; }
    unless (-r $path) { $status_msg = "Error: sin permiso de lectura: $name"; return; }
    my $size = -s $path;
    $size = 0 unless defined $size;
    if ($size > $PANEL_MAX_BYTES) {
        $status_msg = sprintf("Error: archivo demasiado grande (%.0f MB, maximo %d MB): %s",
            $size / 1048576, $PANEL_MAX_BYTES / 1048576, $name);
        return;
    }
    my $problem = panel_inspect_file($path) // '';
    if ($problem eq 'binary') {
        $status_msg = "Error: parece un archivo binario, no se abre: $name";
        return;
    }
    if ($size > $PANEL_CONFIRM_BYTES) {
        my $ans = lc ask_input(sprintf("%s pesa %.1f MB. ¿Abrir? (s/N): ", $name, $size / 1048576));
        unless (I18n::yes($ans)) { $status_msg = "Apertura cancelada"; return; }
    }
    if ($problem eq 'encoding') {
        my $ans = lc ask_input("$name no es UTF-8 valido; al guardar se reemplazaran bytes. ¿Abrir? (s/N): ");
        unless (I18n::yes($ans)) { $status_msg = "Apertura cancelada"; return; }
    }
    # open_in_tabs = no: se reutiliza la pestana actual si no tiene cambios sin guardar
    # (si los tiene, se abre otra para no perderlos).
    my $kept_dirty = (!$open_in_tabs && $dirty) ? 1 : 0;
    if (open_tab($path, !$open_in_tabs && !$dirty)) {
        $panel_focus = 0;
        $status_msg = "Pestana abierta (el archivo anterior tiene cambios sin guardar): $filename" if $kept_dirty;
    }
}

# Despliega las carpetas que contienen $abs para que la fila sea visible.
# Con $reroot, si queda fuera de la raiz actual, cambia la raiz a su carpeta.
sub panel_reveal_path {
    my ($abs, $reroot) = @_;
    return 0 unless defined($abs) && length($abs);
    my $prefix = $panel_root eq '/' ? '/' : "$panel_root/";
    if (index($abs, $prefix) != 0) {
        return 0 unless $reroot;
        my $dir = File::Basename::dirname($abs);
        return 0 unless -d $dir && -r $dir && -x $dir;
        $panel_root = $dir;
        %panel_expanded = ();
        $prefix = $panel_root eq '/' ? '/' : "$panel_root/";
    }
    my @parts = split m{/}, substr($abs, length $prefix);
    pop @parts;                                  # la ultima parte es el propio archivo
    my $p = $panel_root;
    for my $part (@parts) {
        $p = File::Spec->catdir($p, $part);
        last unless -d $p && -r $p && -x $p;
        $panel_expanded{$p} = 1;
    }
    return 1;
}

# --- Interfaz de la busqueda ---

sub panel_exit_search {
    return unless $panel_mode eq 'search';
    my $sel = $panel_nodes[$panel_sel] ? $panel_nodes[$panel_sel]{path} : '';
    $panel_mode = 'tree';
    $panel_search_active = 0;
    $panel_text_done = '';
    ($panel_sel, $panel_scroll) = (0, 0);
    panel_reveal_path($sel, 0) if length $sel;
    panel_rebuild(length $sel ? $sel : '');
}

# Lleva el cursor a la linea (y columna) de una coincidencia de texto.
sub panel_goto_match {
    my ($n) = @_;
    return unless $n && $n->{line};
    return unless length($filename) && panel_norm_path($filename) eq panel_norm_path($n->{path});
    my $y = $n->{line} - 1;
    $y = $#lines if $y > $#lines;
    $y = 0 if $y < 0;
    $cur_y = $y;
    my $x = 0;
    my ($first) = grep { length } map { panel_fold_lc($_) } split /\s+/, $panel_text_done;
    if (defined $first) {
        my $pos = index(panel_fold_lc($lines[$y] // ''), $first);
        $x = $pos if $pos >= 0;
    }
    $cur_x = $x;
    ensure_visible();
    ensure_horizontal_visible();
    $status_msg = "Linea " . ($cur_y + 1);
}

# Busqueda en vivo: los resultados cambian con cada tecla. Flechas/Re Pag/Av Pag
# mueven la seleccion, Tab cambia entre nombre y contenido, Enter abre, Esc cancela.
sub panel_search_start {
    my ($kind) = @_;
    $panel_search_kind = ($kind && $kind eq 'text') ? 'text' : 'name';
    my $prev = ($panel_mode eq 'tree' && $panel_nodes[$panel_sel]) ? $panel_nodes[$panel_sel]{path} : '';
    panel_build_index();
    $panel_mode = 'search';
    $panel_query = '';
    $panel_text_done = '';
    ($panel_sel, $panel_scroll) = (0, 0);
    $panel_search_active = 1;
    panel_search_apply();

    my $outcome = 'cancel';
    my %hooks;
    $hooks{change} = sub {
        my ($ans) = @_;
        $panel_query = $ans;
        $panel_text_done = '';
        ($panel_sel, $panel_scroll) = (0, 0);
        panel_search_apply();                           # por nombre: en vivo; por contenido: espera a Enter
        panel_clamp();
    };
    $hooks{key} = sub {
        my ($k, $ansref) = @_;
        if    ($k eq KEY_UP)    { $panel_sel-- }
        elsif ($k eq KEY_DOWN)  { $panel_sel++ }
        elsif ($k eq KEY_PPAGE) { $panel_sel -= panel_list_height() }
        elsif ($k eq KEY_NPAGE) { $panel_sel += panel_list_height() }
        elsif ($k eq KEY_HOME)  { $panel_sel = 0 }
        elsif ($k eq KEY_END)   { $panel_sel = scalar(@panel_nodes) - 1 }
        elsif ($k eq "\t") {
            $panel_search_kind = $panel_search_kind eq 'text' ? 'name' : 'text';
            $panel_text_done = '';
            ($panel_sel, $panel_scroll) = (0, 0);
            panel_search_apply();
        }
        elsif ($k eq "\n" || $k eq "\r" || $k eq KEY_ENTER) {
            if ($panel_search_kind eq 'text' && length($$ansref) && $$ansref ne $panel_text_done) {
                @panel_nodes = (panel_msg_node(I18n::t('(buscando...)')));      # primero se muestra el aviso
                ($panel_sel, $panel_scroll) = (0, 0);
                draw_screen();
                $panel_text_done = $$ansref;
                panel_search_apply();
                my $count = scalar grep { $_->{kind} ne 'msg' } @panel_nodes;
                $status_msg = $count ? "$count coincidencia(s)" : "Sin coincidencias";
            } else {
                $outcome = 'accept';
                return 'accept';
            }
        }
        elsif ($k eq "\x1b") { return 'cancel'; }
        else { return undef; }
        panel_clamp();
        return 'handled';
    };
    ask_input("Buscar (Tab: nombre/contenido, Enter: abrir, Esc: salir): ", '', \%hooks);
    $panel_search_active = 0;

    if ($outcome ne 'accept') {                         # Esc: volver al arbol como estaba
        $panel_mode = 'tree';
        $panel_text_done = '';
        ($panel_sel, $panel_scroll) = (0, 0);
        panel_rebuild(length $prev ? $prev : '');
        return;
    }
    my $n = $panel_nodes[$panel_sel];
    if (!$n || $n->{kind} eq 'msg') {
        $status_msg = "No hay resultado seleccionado";
        return;
    }
    panel_activate();
}

# Muestra en el arbol el archivo que se esta editando.
sub panel_locate_current {
    unless (length $filename) {
        $status_msg = "No hay archivo actual para ubicar";
        return;
    }
    my $abs = panel_canon($filename);
    panel_exit_search();
    unless (panel_reveal_path($abs, 1)) {
        $status_msg = "Error: no se puede ubicar el archivo actual";
        return;
    }
    panel_rebuild($abs);
    $status_msg = "Archivo ubicado: " . panel_display_name(File::Basename::basename($abs));
}

# --- Crear, renombrar, borrar ---

# Carpeta donde se creara algo: la seleccionada, o la que contiene al archivo.
sub panel_target_dir {
    my $n = $panel_nodes[$panel_sel];
    return $panel_root unless $n && length($n->{path});
    return $n->{path} if $n->{kind} eq 'dir';
    return File::Basename::dirname($n->{path});
}

# Valida un nombre escrito por el usuario. Devuelve (bytes, undef) si es
# valido, (undef, mensaje) si no, y (undef, undef) si se cancelo.
sub panel_check_name {
    my ($name) = @_;
    $name = '' unless defined $name;
    $name =~ s/^\s+|\s+$//g;
    return (undef, undef) unless length $name;
    return (undef, "Error: el nombre no puede contener / ni caracteres de control")
        if $name =~ m{/} || $name =~ /\p{Cc}/;
    return (undef, "Error: nombre no valido") if $name eq '.' || $name eq '..';
    my $bytes = encode('UTF-8', $name);
    return (undef, "Error: nombre demasiado largo (maximo 255 bytes)") if length($bytes) > 255;
    return ($bytes, undef);
}

# El modo solo lectura tambien protege el sistema de archivos: sin crear, renombrar ni borrar.
sub panel_readonly_guard {
    return 0 unless $readonly;
    $status_msg = "Error: modo solo lectura, no se puede crear, renombrar ni borrar";
    return 1;
}

sub panel_search_guard {
    return 0 unless $panel_mode eq 'search';
    $status_msg = "Error: sal de la busqueda (Esc) para crear, renombrar o borrar";
    return 1;
}

sub panel_new_entry {
    my ($is_dir) = @_;
    return if panel_readonly_guard() || panel_search_guard();
    my $dir = panel_target_dir();
    my $where = panel_display_name($dir eq $panel_root ? $panel_root : File::Basename::basename($dir));
    my ($bytes, $err) = panel_check_name(
        ask_input(($is_dir ? "Nueva carpeta" : "Nuevo archivo") . " en $where: "));
    if (defined $err) { $status_msg = $err; return; }
    return unless defined $bytes;
    my $path = File::Spec->catfile($dir, $bytes);
    my $name = panel_display_name($bytes);
    if (-e $path || -l $path) { $status_msg = "Error: ya existe $name"; return; }
    if ($is_dir) {
        unless (mkdir($path, 0777)) { $status_msg = "Error: no se pudo crear la carpeta: $!"; return; }
    } else {
        my $fh;
        unless (sysopen($fh, $path, O_WRONLY | O_CREAT | O_EXCL, 0666)) {
            $status_msg = "Error: no se pudo crear el archivo: $!";
            return;
        }
        close $fh;
    }
    $panel_expanded{$dir} = 1 if $dir ne $panel_root;
    panel_rebuild($path);
    if ($is_dir) {
        $status_msg = "Carpeta creada: $name";
    } else {
        panel_open_file($path);                 # archivo nuevo: abrirlo para editarlo
    }
}

# Actualiza pestanas, carpetas desplegadas y archivo actual tras renombrar.
sub panel_after_rename {
    my ($old, $new) = @_;
    my $remap = sub {
        my ($p) = @_;
        return $p unless defined($p) && length($p);
        my $c = panel_canon($p);
        return $new if $c eq $old;
        return $new . substr($c, length $old) if index($c, "$old/") == 0;
        return $p;
    };
    my %expanded;
    $expanded{ $remap->($_) } = 1 for keys %panel_expanded;
    %panel_expanded = %expanded;
    for my $i (0 .. $#tabs) {
        next if $i == $tab_index;
        my $t = $tabs[$i] or next;
        $t->{filename} = $remap->($t->{filename});
    }
    if (length $filename) {
        my $nf = $remap->($filename);
        if ($nf ne $filename) {
            remove_recovery();                  # el respaldo del nombre viejo ya no sirve
            $filename = $nf;
            invalidate_layout();
        }
    }
}

sub panel_rename {
    return if panel_readonly_guard() || panel_search_guard();
    my $n = $panel_nodes[$panel_sel];
    unless ($n && $n->{kind} ne 'msg' && length $n->{path}) {
        $status_msg = "Error: no hay nada seleccionado";
        return;
    }
    my $old = $n->{path};
    my $dir = File::Basename::dirname($old);
    my $oldname = File::Basename::basename($old);
    my $shown = panel_true_name($oldname);      # el nombre real, para editarlo
    my $input = ask_input("Renombrar a: ", $shown);
    return if $input eq $shown;                 # sin cambios o cancelado
    my ($bytes, $err) = panel_check_name($input);
    if (defined $err) { $status_msg = $err; return; }
    return unless defined $bytes;
    return if $bytes eq $oldname;
    my $new = File::Spec->catfile($dir, $bytes);
    if (-e $new || -l $new) { $status_msg = "Error: ya existe " . panel_display_name($bytes); return; }
    unless (rename($old, $new)) { $status_msg = "Error: no se pudo renombrar: $!"; return; }
    panel_after_rename($old, $new);
    panel_rebuild($new);
    $status_msg = "Renombrado a " . panel_display_name($bytes);
}

# Solo borra archivos, enlaces y carpetas VACIAS, y nunca algo que este
# abierto en el editor. El borrado es permanente (no hay papelera).
sub panel_delete {
    return if panel_readonly_guard() || panel_search_guard();
    my $n = $panel_nodes[$panel_sel];
    unless ($n && $n->{kind} ne 'msg' && length $n->{path}) {
        $status_msg = "Error: no hay nada seleccionado";
        return;
    }
    my $path = $n->{path};
    my $name = panel_show($n->{name});
    my $canon = panel_canon($path);
    my @open;
    push @open, panel_canon($filename) if length $filename;
    for my $i (0 .. $#tabs) {
        next if $i == $tab_index;
        my $t = $tabs[$i] or next;
        push @open, panel_canon($t->{filename}) if length($t->{filename} // '');
    }
    if (grep { $_ eq $canon } @open) {
        $status_msg = "Error: esta abierto en el editor, no se borra: $name";
        return;
    }
    if ($n->{kind} eq 'dir') {
        my $dh;
        unless (opendir($dh, $path)) { $status_msg = "Error: no se puede leer la carpeta: $!"; return; }
        my @inside = grep { $_ ne '.' && $_ ne '..' } readdir($dh);
        closedir($dh);
        if (@inside) {
            $status_msg = "Error: la carpeta no esta vacia (solo se borran carpetas vacias): $name";
            return;
        }
    }
    my $what = $n->{kind} eq 'dir' ? 'la carpeta vacia' : ($n->{kind} eq 'dirlink' ? 'el enlace' : 'el archivo');
    my $ans = lc ask_input("¿Borrar $what \"$name\"? Es permanente. (s/N): ");
    unless (I18n::yes($ans)) { $status_msg = "Borrado cancelado"; return; }
    my $ok = $n->{kind} eq 'dir' ? rmdir($path) : unlink($path);
    unless ($ok) { $status_msg = "Error: no se pudo borrar: $!"; return; }
    delete $panel_expanded{$path};
    panel_rebuild();                            # la seleccion pasa al elemento siguiente
    $status_msg = "Eliminado: $name";
}

# --- Utilidades ---

# Copia la ruta absoluta al portapapeles del editor (se pega con Ctrl+U).
sub panel_copy_path {
    my $n = $panel_nodes[$panel_sel];
    unless ($n && length $n->{path}) {
        $status_msg = "Error: no hay nada seleccionado";
        return;
    }
    my $text = panel_true_name($n->{path});     # al pegar se necesita la ruta real
    @clipboard_lines = ($text);
    $clipboard_text = $text;
    $clipboard_is_line = 0;
    $status_msg = "Ruta copiada: " . panel_show($text);
}

sub panel_goto {
    my $input = ask_input("Ir a carpeta (ruta absoluta, relativa o ~): ");
    $input =~ s/^\s+|\s+$//g;
    return unless length $input;
    my $p = encode('UTF-8', $input);
    my $home = defined($ENV{HOME}) && length($ENV{HOME}) ? $ENV{HOME} : '/';
    $p =~ s{^~(?=/|\z)}{$home};
    $p = File::Spec->rel2abs($p, $panel_root);
    my $real = eval { Cwd::abs_path($p) };
    $p = $real if defined($real) && length($real);
    if (-d $p) {
        panel_set_root($p);
        $status_msg = "Carpeta: " . panel_display_name($panel_root) if $panel_root eq panel_canon($p);
    } elsif (-f $p) {
        panel_set_root(File::Basename::dirname($p), $p);
    } else {
        $status_msg = "Error: no existe " . panel_display_name($p);
    }
}

sub panel_cycle_sort {
    my %next = (name => 'date', date => 'size', size => 'name');
    $panel_sort = $next{$panel_sort} || 'name';
    panel_rebuild();
    my %desc = (name => 'por nombre', date => 'por fecha (recientes primero)', size => 'por tamaño (mayores primero)');
    $status_msg = "Orden: $desc{$panel_sort}";
}

sub panel_resize {
    my ($delta) = @_;
    my $w = panel_width() + $delta;
    my $max = int($max_x / 2);
    $w = $max if $w > $max;
    $w = 20 if $w < 20;
    $panel_width_pref = $w;
    invalidate_layout();
    panel_clamp();
    eval { clear() };
}

# --- Acciones sobre la seleccion ---

sub panel_activate {
    my $n = $panel_nodes[$panel_sel] or return;
    my $kind = $n->{kind};
    if ($panel_mode eq 'search') {
        if    ($kind eq 'dir' || $kind eq 'dirlink') { panel_set_root($n->{path}); }
        elsif ($kind eq 'file')  { panel_open_file($n->{path}); panel_goto_match($n) if $n->{line}; }
        elsif ($kind eq 'other') { $status_msg = "Error: no es un archivo regular: " . panel_show($n->{name}); }
        return;
    }
    if    ($kind eq 'dir')     { panel_toggle_dir($n); }
    elsif ($kind eq 'dirlink') { panel_set_root($n->{path}); }
    elsif ($kind eq 'file')    { panel_open_file($n->{path}); }
    elsif ($kind eq 'other')   { $status_msg = "Error: no es un archivo regular: " . panel_show($n->{name}); }
}

sub panel_right {
    my $n = $panel_nodes[$panel_sel] or return;
    if ($panel_mode eq 'tree' && $n->{kind} eq 'dir' && $panel_expanded{ $n->{path} }) {
        my $next = $panel_nodes[$panel_sel + 1];
        $panel_sel++ if $next && $next->{depth} > $n->{depth};
    } else {
        panel_activate();
    }
}

sub panel_left {
    if ($panel_mode eq 'search') { panel_exit_search(); return; }
    my $n = $panel_nodes[$panel_sel] or return;
    if ($n->{kind} eq 'dir' && $panel_expanded{ $n->{path} }) {
        delete $panel_expanded{ $n->{path} };
        panel_rebuild($n->{path});
    } elsif ($n->{depth} > 0) {
        for (my $i = $panel_sel - 1; $i >= 0; $i--) {
            my $p = $panel_nodes[$i];
            if ($p->{kind} eq 'dir' && $p->{depth} < $n->{depth}) { $panel_sel = $i; last; }
        }
    } else {
        panel_go_up();
    }
}

# Descripcion del modo de pantalla (para el comando "pantalla" y la tecla i del panel).
sub screen_info {
    my $locale = eval { POSIX::setlocale(POSIX::LC_CTYPE()) } // '?';
    my $mode = $curses_wide ? 'Curses con UTF-8 ancho'
             : $panel_raw   ? 'Curses sin UTF-8 ancho: dibujo directo en la terminal'
             :                'Curses sin UTF-8 ancho: solo ASCII';
    return "Pantalla: $mode (locale $locale)";
}

# Abre el panel (si hace falta) y le da el foco.
sub panel_enter {
    panel_init_root();
    my $was_open = $panel_open;
    $panel_open = 1;
    unless (panel_width()) {
        $panel_open = $was_open;
        $status_msg = "Error: terminal muy estrecha para el panel (minimo 70 columnas)";
        return;
    }
    $panel_focus = 1;
    invalidate_layout();
    eval { clear() };
    my $current = panel_canon($filename);
    panel_reveal_path($current, 0) if $panel_mode eq 'tree' && length $current;
    panel_rebuild($current);
}

sub panel_close {
    $panel_open = 0;
    $panel_focus = 0;
    invalidate_layout();
    eval { clear() };
}

# Devuelve 1 si el panel consumio la tecla y 0 si debe atenderla el editor
# (Ctrl+Q, Ctrl+S y F1 siguen funcionando con el foco en el panel).
sub panel_handle_key {
    my ($ch) = @_;
    if ($ch eq $panel_key) {
        panel_close();
        $status_msg = "Panel de archivos cerrado";
        return 1;
    }
    return 0 if $ch eq "\cQ" || $ch eq "\cS" || $ch eq KEY_F(1) || $ch eq KEY_F(5);
    if ($ch eq "\0BRACKETED_PASTE") { $paste_payload = ''; return 1; }
    if ($ch eq KEY_RESIZE) { update_dimensions(); return 1; }

    if    ($ch eq KEY_UP)    { $panel_sel-- }
    elsif ($ch eq KEY_DOWN)  { $panel_sel++ }
    elsif ($ch eq KEY_PPAGE) { $panel_sel -= panel_list_height() }
    elsif ($ch eq KEY_NPAGE) { $panel_sel += panel_list_height() }
    elsif ($ch eq KEY_HOME)  { $panel_sel = 0 }
    elsif ($ch eq KEY_END)   { $panel_sel = scalar(@panel_nodes) - 1 }
    elsif ($ch eq KEY_RIGHT) { panel_right() }
    elsif ($ch eq KEY_LEFT)  { panel_left() }
    elsif ($ch eq "\n" || $ch eq "\r" || $ch eq KEY_ENTER) { panel_activate() }
    elsif ($ch eq KEY_BACKSPACE || $ch eq chr(127) || $ch eq "\x08") { panel_go_up() }
    elsif ($ch eq '/') { panel_search_start('name') }
    elsif ($ch eq 'f') { panel_search_start('text') }
    elsif ($ch eq 'a') { panel_new_entry(0) }
    elsif ($ch eq 'A') { panel_new_entry(1) }
    elsif ($ch eq 'm' || $ch eq KEY_F(2)) { panel_rename() }
    elsif ($ch eq 'x' || $ch eq KEY_DC) { panel_delete() }
    elsif ($ch eq 'g') { panel_goto() }
    elsif ($ch eq 'c') { panel_locate_current() }
    elsif ($ch eq 'y') { panel_copy_path() }
    elsif ($ch eq 'o') { panel_cycle_sort() }
    elsif ($ch eq '>' || $ch eq '+') { panel_resize(2) }
    elsif ($ch eq '<' || $ch eq '-') { panel_resize(-2) }
    elsif ($ch eq '0') {
        $panel_width_pref = 0;
        invalidate_layout();
        eval { clear() };
        $status_msg = "Ancho del panel automatico";
    }
    elsif ($ch eq '?') { show_help() }
    elsif ($ch eq 'i') { $status_msg = screen_info() }
    elsif ($ch eq '.') {
        $panel_show_hidden = !$panel_show_hidden;
        $panel_index_key = '';
        panel_rebuild();
        $status_msg = $panel_show_hidden ? "Archivos ocultos activado" : "Archivos ocultos desactivado";
    }
    elsif ($ch eq 'r' || $ch eq 'R') {
        $panel_index_key = '';
        panel_rebuild();
        $status_msg = "Panel actualizado";
    }
    elsif ($ch eq "\x1b") {
        if ($panel_mode eq 'search') { panel_exit_search(); }   # primero se sale de la busqueda
        else { $panel_focus = 0; }
    }
    elsif ($ch eq "\t") { $panel_focus = 0 }
    panel_clamp();
    return 1;
}

# Escribe un trozo del panel. Banderas: 1 = inverso, 2 = negrita, 4 = tenue;
# $color = 0..5 (indice de la paleta del editor). Con dibujo directo ($panel_raw)
# el trozo se pinta en la terminal tras refresh(); si no, lo dibuja Curses.
sub panel_put {
    my ($y, $x, $text, $flags, $color) = @_;
    $flags ||= 0;
    if ($panel_raw) {
        push @overlay, [$y, $x, $text, $flags, $color];
        return;
    }
    my $attr = (($flags & 1) ? A_REVERSE : 0) | (($flags & 2) ? A_BOLD : 0) | (($flags & 4) ? A_DIM : 0);
    $attr |= panel_color($color) if defined $color;
    attron($attr) if $attr;
    caddstr($y, $x, $text);
    attroff($attr) if $attr;
}

sub draw_panel {
    my $pw = panel_width();
    return unless $pw;
    my $h = text_view_height();
    my $inner = $pw - 1;                # la ultima columna es el separador
    my $search = $panel_mode eq 'search';
    my $active = ($panel_focus || $panel_search_active) ? 1 : 0;
    my $total = scalar @panel_nodes;

    # Con dibujo directo se repinta toda la region en cada cuadro: no quedan restos.
    if ($panel_raw) {
        panel_put($_, 0, ' ' x $pw, 0) for 0 .. $h;
    }

    my %open_tabs;
    for my $i (0 .. $#tabs) {
        next if $i == $tab_index;
        my $t = $tabs[$i] or next;
        $open_tabs{ panel_canon($t->{filename}) } = 1 if length($t->{filename} // '');
    }
    my $current = panel_canon($filename);

    # Titulo: carpeta raiz (se conserva el final de la ruta) o busqueda activa.
    my $title;
    if ($search) {
        my $count = scalar grep { $_->{kind} ne 'msg' } @panel_nodes;
        my $label = $panel_search_kind eq 'text' ? 'Texto' : 'Nombre';
        $title = panel_fit(panel_show(sprintf(" %s: %s (%d)", $label, $panel_query, $count)), $inner, 'head');
    } else {
        $title = panel_fit(' ' . panel_display_name($panel_root), $inner, 'tail');
    }
    panel_put(0, 0, $title, 1 | ($active ? 2 : 0));

    # Filas del arbol (o de los resultados).
    for my $i (0 .. panel_list_height() - 1) {
        my $idx = $panel_scroll + $i;
        my $n = $panel_nodes[$idx] or last;
        my $y = $i + 1;
        my $kind = $n->{kind};
        my $selected = ($active && $idx == $panel_sel) ? 1 : 0;
        my $is_cur  = ($kind eq 'file' && $n->{path} eq $current) ? 1 : 0;
        my $is_open = ($is_cur || ($kind eq 'file' && $open_tabs{ $n->{path} })) ? 1 : 0;

        # Guias del arbol, recortadas por la izquierda en niveles muy profundos.
        my $lead = '';
        if (!$search && $n->{depth} > 0) {
            $lead = '  ' . ($n->{prefix} // '') . ($n->{last} ? $PG{last} : $PG{mid});
            my $max_lead = $inner - 12;
            $max_lead = 2 if $max_lead < 2;
            $lead = substr($lead, -$max_lead) if length($lead) > $max_lead;
        }
        my $lead_w = length $lead;

        my $icon = $kind eq 'msg' ? '' : '  ';
        $icon = ($n->{expanded} ? "$PG{open} " : "$PG{closed} ") if $kind eq 'dir';
        $icon = "$PG{closed} " if $kind eq 'dirlink';
        my $name_plain = $n->{name};
        my $name = panel_show($name_plain);
        my $suffix = '';
        $suffix .= '/' if $kind eq 'dir';
        $suffix .= '@' if $kind eq 'dirlink';
        $suffix .= " $PG{bullet}" if $is_open;

        # Columna derecha: tamaño (o fecha si se ordena por fecha), solo en archivos del arbol.
        my $right = '';
        if (!$search && $kind eq 'file') {
            $right = $panel_sort eq 'date' ? panel_fmt_date($n->{mtime}) : panel_fmt_size($n->{size});
        }
        my $left = $icon . $name . $suffix;
        my $avail = $inner - $lead_w;
        $avail = 1 if $avail < 1;
        my $show_right = (length($right) && $avail - visual_width($left) >= length($right) + 1) ? 1 : 0;
        my $mid_w = $avail - ($show_right ? length($right) + 1 : 0);

        # Estilo de la fila.
        my ($fl, $col) = (0, undef);
        my $hidden = (!$search && substr($n->{name}, 0, 1) eq '.') ? 1 : 0;
        if    ($kind eq 'dir')     { ($fl, $col) = $indent_colors_enabled ? (0, 0) : (2, undef); }
        elsif ($kind eq 'dirlink') { ($fl, $col) = $indent_colors_enabled ? (0, 3) : (4, undef); }
        elsif ($is_cur)            { ($fl, $col) = (2, 2); }
        elsif ($kind eq 'other' || $kind eq 'msg') { $fl = 4; }
        ($fl, $col) = (4, undef) if $hidden && !$is_cur;

        # Trozos [texto, banderas, color] cuyo ancho suma exactamente $mid_w.
        my @pieces;
        my $left_w = visual_width($left);
        my $dirtxt = ($search && length($n->{dirpart} // '')) ? '  ' . panel_show($n->{dirpart}) . '/' : '';
        if ($left_w >= $mid_w) {
            push @pieces, [panel_fit($left, $mid_w, 'head'), $fl, $col];
        } else {
            my @spans;
            @spans = panel_match_spans($n->{lname})
                if $search && $panel_search_kind eq 'name' && !$selected && defined($n->{lname})
                   && @panel_tokens && length($n->{lname}) == length($name_plain) && $name eq $name_plain;
            if (@spans) {                                # resalta lo que coincide con la consulta
                push @pieces, [$icon, $fl, $col];
                my $pos = 0;
                for my $sp (@spans) {
                    my ($s, $l) = @$sp;
                    push @pieces, [substr($name, $pos, $s - $pos), $fl, $col] if $s > $pos;
                    push @pieces, [substr($name, $s, $l), 2, 1];
                    $pos = $s + $l;
                }
                push @pieces, [substr($name, $pos) . $suffix, $fl, $col];
            } else {
                push @pieces, [$left, $fl, $col];
            }
            my $rest = $mid_w - $left_w;
            if (length $dirtxt && $rest >= 8) {            # con menos espacio la carpeta no aporta nada
                push @pieces, [panel_fit($dirtxt, $rest, 'tail'), 4, undef];
            } else {
                push @pieces, [' ' x $rest, 0, undef] if $rest > 0;
            }
        }

        if ($selected) {
            panel_put($y, 0, $lead . join('', map { $_->[0] } @pieces) . ($show_right ? ' ' . $right : ''), 1);
            next;
        }
        panel_put($y, 0, $lead, 4) if length $lead;
        my $x = $lead_w;
        for my $p (@pieces) {
            panel_put($y, $x, $p->[0], $p->[1], $p->[2]);
            $x += visual_width($p->[0]);
        }
        panel_put($y, $inner - length($right), $right, 4) if $show_right;
    }

    # Pie: atajos con el foco; posicion y orden sin foco.
    my $foot;
    my $node = $panel_nodes[$panel_sel];
    if ($panel_search_active) {
        $foot = $panel_search_kind eq 'text' ? I18n::t(' Tab:nombre  Enter:buscar/abrir') : I18n::t(' Tab:texto  Enter:abrir  Esc');
    } elsif ($search && $panel_focus) {
        $foot = ($node && defined $node->{snippet}) ? ' ' . $node->{snippet} : I18n::t(' Esc: arbol  / nombre  f texto');
    } elsif ($panel_focus) {
        $foot = I18n::t(' ? ayuda  / buscar  a nuevo');
    } elsif ($search) {
        $foot = I18n::t(' Esc en el panel: arbol');
    } else {
        $foot = sprintf(' %d/%d  %s%s', ($total ? $panel_sel + 1 : 0), $total,
            I18n::t($PANEL_SORT_LABEL{$panel_sort}), $panel_show_hidden ? '  ' . I18n::t('+ocultos') : '');
    }
    panel_put($h, 0, panel_fit(panel_show($foot), $inner, 'head'), 4);

    # Separador con barra de desplazamiento: ┃ marca la parte visible.
    my $lh = panel_list_height();
    my ($thumb_start, $thumb_end) = (-1, -2);
    if ($total > $lh) {
        my $size = int($lh * $lh / $total);
        $size = 1 if $size < 1;
        my $start = int($panel_scroll * ($lh - $size) / ($total - $lh));
        ($thumb_start, $thumb_end) = ($start, $start + $size - 1);
    }
    for my $y (0 .. $h) {
        my $row = $y - 1;
        if ($y >= 1 && $row >= $thumb_start && $row <= $thumb_end) {
            panel_put($y, $pw - 1, $PG{thumb}, 2);
        } else {
            panel_put($y, $pw - 1, $PG{sep}, 4);
        }
    }
}

# --- Ayuda -----------------------------------------------------------
# Cada seccion es [titulo, [ [tecla, descripcion], ... ]]
my @HELP_SECTIONS = (
    ['ARCHIVO', [
        ['Ctrl+S',          'Guardar'],
        ['Ctrl+G',          'Guardar como...'],
        ['Ctrl+Q',          'Salir (pregunta si hay cambios sin guardar)'],
        ['Recuperacion',    'Autoguardado centralizado; se ofrece al reiniciar'],
        ['Ruta',            'EDIT_RECOVERY_DIR o --recovery-dir DIRECTORIO'],
        ['F5',              'Paleta de comandos'],
        ['Ctrl+U',          'Pegar portapapeles del sistema o usar la copia interna; wl-clipboard, xclip o xsel'],
        ['--readonly',      'Abrir en modo solo lectura'],
        ['config',          'XDG_CONFIG_HOME/perl-editor/config o --config'],
        ['Pestanas',        'F5: tab RUTA; F5: next para cambiar'],
        [$panel_key_name,   'Panel de archivos: abrir y enfocar (cerrar si ya tiene el foco)'],
    ]],
    ['PANEL DE ARCHIVOS', [
        ['Arriba / Abajo',  'Mover la seleccion (tambien Re Pag, Av Pag, Inicio, Fin)'],
        ['Enter / Derecha', 'Abrir el archivo o desplegar la carpeta'],
        ['Izquierda',       'Contraer la carpeta o ir a la carpeta contenedora'],
        ['Retroceso',       'Subir a la carpeta superior'],
        ['/',               'Buscar por nombre mientras escribes (sin tildes ni mayusculas; * ? carpeta/nombre)'],
        ['f',               'Buscar texto dentro de los archivos (Enter busca; Enter abre en esa linea)'],
        ['  en la busqueda','Tab nombre/contenido, flechas mueven los resultados, Esc vuelve'],
        ['a / A',           'Nuevo archivo / nueva carpeta (en la carpeta seleccionada)'],
        ['m  o  F2',        'Renombrar'],
        ['x  o  Supr',      'Borrar (confirma; solo archivos y carpetas vacias)'],
        ['g',               'Ir a una carpeta escribiendo la ruta (acepta ~)'],
        ['c',               'Ubicar en el arbol el archivo que se edita'],
        ['y',               'Copiar la ruta (se pega con Ctrl+U)'],
        ['o',               'Ordenar: nombre, fecha, tamano'],
        ['< / >  y  0',     'Ancho del panel: menos / mas / automatico'],
        ['.',               'Mostrar / ocultar archivos ocultos'],
        ['r',               'Actualizar el listado'],
        ['?',               'Esta ayuda'],
        ['i',               'Modo de pantalla (Curses ancha, dibujo directo o ASCII)'],
        ['F5',              'Paleta de comandos (tambien con el foco en el panel)'],
        ['Esc / Tab',       'Volver al editor sin cerrar el panel'],
        ['F5 files',        'Abrir el panel desde la paleta de comandos'],
        ['config',          'panel_key = ctrl+LETRA ; panel_open = yes ; panel_unicode / panel_overlay = auto|yes|no'],
        ['config',          'panel_show_hidden = yes   el panel arranca mostrando archivos ocultos'],
        ['config',          'search_hidden = yes|no|follow   la busqueda incluye ocultos (follow: segun la tecla .)'],
        ['config',          'open_in_tabs = yes|no   no: reutiliza la pestana actual si no tiene cambios'],
    ]],
    ['MOVERSE', [
        ['Flechas',         'Mover el cursor'],
        ['Home / End',      'Inicio / fin de la linea'],
        ['Re Pag / Av Pag', 'Subir / bajar una pagina'],
        ['Ctrl+T',          'Ir al inicio del archivo'],
        ['Ctrl+E',          'Ir al final del archivo'],
        ['Ctrl+L',          'Ir a un numero de linea'],
    ]],
    ['BUSCAR', [
        ['Ctrl+F',          'Buscar texto; usa re:patron para expresiones regulares'],
        ['F3',              'Siguiente coincidencia'],
        ['F4',              'Coincidencia anterior'],
        ['Ctrl+R',          'Reemplazar literal o regex: todas / confirmando / una sola'],
        ['re:patron',       'Activa regex; los grupos se pueden usar como $1, $2 en reemplazo'],
    ]],
    ['SELECCION', [
        ['Ctrl+A',          'Seleccionar todo'],
        ['Ctrl+6 / F8',     'Marcar inicio; mueve el cursor para extenderla'],
        ['Esc',             'Cancelar la seleccion'],
        ['Ctrl+C',          'Copiar (la linea si no hay seleccion)'],
        ['Ctrl+X',          'Cortar (la linea si no hay seleccion)'],
        ['Ctrl+U',          'Pegar'],
        ['Portapapeles',    'Conserva UTF-8 y saltos; Ctrl+U pega internamente'],
        ['(escribir)',      'Con seleccion activa, reemplaza el texto'],
    ]],
    ['EDICION', [
        ['Ctrl+Z / Ctrl+Y', 'Deshacer / rehacer'],
        ['Ctrl+D',          'Duplicar linea o bloque'],
        ['Ctrl+K',          'Borrar linea o bloque'],
        ['Ctrl+P / Ctrl+O', 'Mover linea o bloque arriba / abajo'],
        ['F9',              'Plegar / desplegar bloque actual'],
        ['F10',             'Desplegar todo el archivo'],
        ['F11',             'Plegar bloques principales'],
        ['F12',             'Plegar todos los bloques'],
        ['Tab',             'Insertar 4 espacios (indenta el bloque si hay seleccion)'],
        ['Shift+Tab',       'Quitar sangria (linea o bloque)'],
        ['Ctrl+/',          'Comentar / descomentar segun la extension'],
        ['F6',              'Poner/quitar marcador en la linea'],
        ['F7',              'Ir al siguiente marcador'],
        ['Ctrl+Space',      'Autocompletar; repetir recorre sugerencias'],
        ['F5 sort',         'Ordenar líneas seleccionadas'],
        ['F5 upper/lower',  'Cambiar la línea a mayúsculas/minúsculas'],
        ['F5 match',        'Ir al delimitador coincidente'],
        ['Definicion',      'F5 y escribir def, luego el nombre'],
        ['F2',              'Quitar espacios al final de las lineas'],
    ]],
    ['GUIAS DE SANGRIA', [
        ['Ctrl+B',          'Mostrar / ocultar las guias SOLO en el archivo actual'],
        ['F5 guides',       'Ver si hay guias y por que regla; guides on / off / auto'],
        ['Sin guias',       'Texto corriente: .txt .log .md .csv .rst, README, LICENSE, COPYING...'],
        ['Con guias',       'Codigo y todo lo demas (Perl, Python, JSON, shell, HTML...)'],
        ['config',          'guides_off = .conf, NOTAS, *.cfg   (tipos que NO llevan guias)'],
        ['config',          'guides_on = .md, Makefile          (tipos que SI; ganan a guides_off)'],
        ['config',          'guides_defaults = no   ignora la lista interna de texto corriente'],
        ['config',          'guides_unnamed = yes   guias en el documento sin nombre'],
        ['config',          'indent_guides = no     sin guias salvo guides_on o Ctrl+B'],
        ['Formato',         '.ext = extension | NOMBRE = nombre (README o README.md) | *.log.* = patron'],
        ['Orden',           'guides_on > guides_off > lista interna > sin nombre > indent_guides'],
    ]],
    ['VISTA E INFORMACION', [
        ['Ctrl+N',          'Mostrar / ocultar numeros de linea'],
        ['Ctrl+B',          'Guias de sangria del archivo actual (ver GUIAS DE SANGRIA)'],
        ['Ctrl+W',          'Estadisticas: lineas, palabras, caracteres'],
        ['F1',              'Esta ayuda'],
        ['Soft-wrap',       $soft_wrap ? 'Activado por configuracion' : 'Desactivado (usa scroll horizontal)'],
    ]],
    ['RESALTADO DE SINTAXIS', [
        ['Automatico',      'Lenguaje por extension, nombre o #! (Perl, Bash, Python, JS/TS, C/C++, Java, Go, Rust, SQL, JSON, YAML, TOML, INI, HTML, XML, CSS, Markdown, diff, Makefile, Dockerfile)'],
        ['F5 syntax X',     'Forzar lenguaje X; auto, on, off, list'],
        ['F5 theme X',      'Cambiar tema de colores (default, light, mono)'],
        ['F5 brackets',     'Parejas coloreadas por nivel o por tipo ( ) [ ] { }'],
        ['F5 cursorline',   'Resaltar la linea actual'],
        ['F5 wordhl',       'Subrayar otras apariciones de la palabra bajo el cursor'],
        ['F5 trailing',     'Marcar espacios y tabuladores al final de linea'],
        ['F5 autopair',     'Autocierre de ( [ { " \' ` y Enter entre llaves'],
        ['Ctrl+]',          'Saltar al delimitador pareja (ignora cadenas y comentarios)'],
        ['Error en rojo',   'Delimitador sin pareja, cadena sin cerrar, valor invalido (JSON)'],
        ['Configuracion',   'syntax, syntax_theme, syntax_color.CLASE, syntax_assoc, bracket_colors, auto_pair, cursor_line'],
        ['Linea de comandos', '--highlight ARCHIVO (vuelca ANSI), --syntax LENGUAJE, --list-syntax'],
    ]],
    ['COMANDOS DE F5 (escriba help)', [
        ['save / guardar', 'Guardar (pide nombre si no tiene)'],
        ['save-as RUTA', 'Guardar con otro nombre'],
        ['undo / redo', 'Deshacer / rehacer'],
        ['goto [N]', 'Ir a la linea N (sin N la pregunta)'],
        ['top / bottom', 'Inicio / final del documento'],
        ['tab RUTA', 'Abrir un archivo en una pestana nueva'],
        ['next', 'Cambiar a la siguiente pestana'],
        ['files / panel', 'Abrir el panel de archivos'],
        ['recientes', 'Ver los archivos abiertos recientemente'],
        ['reload', 'Recargar el archivo desde disco'],
        ['insert RUTA', 'Insertar un archivo en el cursor'],
        ['info', 'Ruta, tamano, permisos y estado del archivo'],
        ['stats', 'Lineas, palabras y caracteres'],
        ['pantalla', 'Modo de pantalla y locale'],
        ['messages', 'Ultimos mensajes de estado'],
        ['help', 'Esta ayuda'],
        ['fold / unfold', 'Plegar el bloque actual / desplegar todo'],
        ['fold-top / fold-all', 'Plegar bloques principales / todos'],
        ['mark / next-mark', 'Poner o quitar marcador / ir al siguiente'],
        ['def', 'Ir a la definicion de una funcion o clase'],
        ['match', 'Saltar a la pareja del delimitador'],
        ['comment', 'Comentar o descomentar linea o seleccion'],
        ['trim', 'Quitar espacios al final de TODAS las lineas'],
        ['upper / lower', 'Linea actual a mayusculas / minusculas'],
        ['title', 'Linea o seleccion en formato Titulo'],
        ['sort', 'Ordenar la seleccion A-Z'],
        ['sort-r / sort-n / sort-u', 'Orden inverso / numerico / sin duplicados'],
        ['reverse', 'Invertir el orden de las lineas'],
        ['dedupe / unique', 'Quitar repetidas consecutivas / todas'],
        ['delblank / squeeze', 'Quitar lineas vacias / compactarlas'],
        ['dup', 'Duplicar la linea o la seleccion'],
        ['join', 'Unir lineas en una sola'],
        ['fmt [N]', 'Reformatear el parrafo a N columnas (72)'],
        ['detab / entab', 'Tabuladores a espacios / espacios a tabuladores'],
        ['date / time / datetime', 'Insertar fecha, hora o ambas'],
        ['copy-all', 'Copiar todo el documento al portapapeles'],
        ['system-paste', 'Importar el portapapeles del sistema'],
        ['numbers', 'Mostrar u ocultar numeros de linea'],
        ['tabwidth N', 'Ancho del tabulador (1-16)'],
        ['wrap', 'Alternar ajuste de linea (soft-wrap)'],
        ['guides [on|off|auto]', 'Guias de sangria en este archivo'],
        ['readonly', 'Alternar solo lectura'],
        ['export FORMATO', 'Exportar: txt html md rtf ansi json pdf'],
        ['formats', 'Lista de formatos de exportacion'],
        ['syntax/theme/brackets', 'Resaltado: lenguaje, tema, parejas por nivel o tipo'],
        ['cursorline/autopair', 'Linea actual / autocierre (on|off)'],
        ['wordhl/trailing', 'Palabra bajo el cursor / espacios finales (on|off)'],
        ['matchbrackets', 'Resaltar la pareja bajo el cursor (on|off)'],
    ]],
    ['IDIOMA', [
        ['F5 language',     'Cambiar el idioma de la interfaz (menu); language en|es|pt|auto|list'],
        ['F5 reset',        'Borrar las preferencias guardadas (idioma) y volver a los valores de fabrica'],
        ['Persistencia',    'Se guarda en el archivo prefs junto a la configuracion'],
        ['config',          'language = es|en|pt|auto'],
        ['',                'Idioma inicial (la preferencia guardada con F5 language tiene prioridad)'],
        ['--lang CODIGO',   'Idioma solo para esta sesion (no se guarda)'],
    ]],
);

my @HELP_NOTES = (
    'Con una seleccion, Ctrl+/, Ctrl+D, Ctrl+K, Ctrl+P y Ctrl+O',
    '  actuan sobre todo el bloque de lineas seleccionado.',
    'Las guias de sangria resaltan (negrita) el nivel del cursor y no se',
    '  dibujan en texto corriente (.txt, .log, README...); ver GUIAS DE SANGRIA.',
    'Ctrl+C no interrumpe el programa: el editor usa modo raw.',
    'Si tu terminal no envia Ctrl+6, usa F8 para marcar seleccion.',
);

sub show_help {
    my $keyw = 18;
    my @rows;
    for my $sec (@HELP_SECTIONS) {
        push @rows, { t => 'blank' } if @rows;
        push @rows, { t => 'title', text => I18n::t($sec->[0]) };
        push @rows, { t => 'item', key => I18n::t($_->[0]), desc => I18n::t($_->[1]) } for @{ $sec->[1] };
    }
    push @rows, { t => 'blank' }, { t => 'title', text => I18n::t('NOTAS') };
    push @rows, { t => 'text', text => I18n::t($_) } for @HELP_NOTES;

    my $top = 0;
    while (1) {
        my $view = $max_y - 2;
        $view = 1 if $view < 1;
        my $maxtop = @rows - $view;
        $maxtop = 0 if $maxtop < 0;
        $top = 0 if $top < 0;
        $top = $maxtop if $top > $maxtop;

        clear();
        attron(A_REVERSE);
        my $title = I18n::t(" AYUDA - Editor de texto en Perl ");
        caddstr(0, 0, substr($title . (" " x $max_x), 0, $max_x - 1));
        attroff(A_REVERSE);

        for my $i (0 .. $view - 1) {
            my $r = $rows[$top + $i] or last;
            my $y = $i + 1;
            if ($r->{t} eq 'title') {
                attron(A_BOLD);
                caddstr($y, 1, substr($r->{text}, 0, $max_x - 2));
                attroff(A_BOLD);
            } elsif ($r->{t} eq 'item') {
                attron(A_BOLD);
                caddstr($y, 3, substr(sprintf("%-*s", $keyw, $r->{key}), 0, $max_x - 4));
                attroff(A_BOLD);
                my $room = $max_x - 4 - $keyw - 1;
                caddstr($y, 3 + $keyw, substr($r->{desc}, 0, $room)) if $room > 0;
            } elsif ($r->{t} eq 'text') {
                caddstr($y, 3, substr($r->{text}, 0, $max_x - 4));
            }
        }

        my $last = $top + $view;
        $last = scalar(@rows) if $last > @rows;
        attron(A_REVERSE);
        my $foot = I18n::t(sprintf(" Flechas / Re Pag: desplazar | q o Esc: cerrar | %d-%d de %d ",
            $top + 1, $last, scalar(@rows)));
        caddstr($max_y - 1, 0, substr($foot . (" " x $max_x), 0, $max_x - 1));
        attroff(A_REVERSE);
        refresh();

        my $k = read_key();
        next unless defined $k;
        last if $k eq 'q' || $k eq 'Q' || $k eq "\x1b" || $k eq "\n" || $k eq "\r"
             || $k eq KEY_ENTER || $k eq "\cH" || $k eq KEY_F(1);
        if    ($k eq KEY_UP)     { $top-- }
        elsif ($k eq KEY_DOWN)   { $top++ }
        elsif ($k eq KEY_PPAGE)  { $top -= $view }
        elsif ($k eq KEY_NPAGE)  { $top += $view }
        elsif ($k eq KEY_HOME)   { $top = 0 }
        elsif ($k eq KEY_END)    { $top = $maxtop }
        elsif ($k eq KEY_RESIZE) { update_dimensions(); }
    }
}
# -----------------------------------------------------------------------

sub char_visual_width {
    my ($c) = @_;
    return 0 if $c eq "\x{200B}" || $c eq "\x{200C}" || $c eq "\x{200D}";
    my $w = mbwidth($c);
    return $w < 0 ? 0 : $w;
}

sub visual_width {
    my ($s) = @_;
    my $key = $indent_width . "\0" . $s;
    return $visual_width_cache{$key} if exists $visual_width_cache{$key};
    my $w = 0;
    for my $c (split //, $s) {
        $w += ($c eq "\t") ? ($indent_width - ($w % $indent_width)) : char_visual_width($c);
    }
    $visual_width_cache{$key} = $w;
    return $w;
}

sub visual_columns {
    my ($s) = @_;
    my $key = $indent_width . "\0" . $s;
    return $visual_columns_cache{$key} if exists $visual_columns_cache{$key};
    my @columns = (0);
    my $w = 0;
    for my $c (split //, $s) {
        $w += ($c eq "\t") ? ($indent_width - ($w % $indent_width)) : char_visual_width($c);
        push @columns, $w;
    }
    $visual_columns_cache{$key} = \@columns;
    return $visual_columns_cache{$key};
}

# Devuelve un tramo sin cortar un glifo de ancho doble ni una secuencia de
# ancho cero. El texto se mantiene Unicode internamente; solo se codifica al
# entrar en Curses mediante caddstr().
sub visual_slice {
    my ($s, $from, $width) = @_;
    return '' if $width <= 0;
    if ($from >= 0 && $s !~ /[^\x00-\x7F]/) {
        return substr($s, $from, $width);
    }
    my $out = '';
    my $pos = 0;
    my $limit = $from + $width;
    for my $c (split //, $s) {
        my $cw = $c eq "\t" ? ($indent_width - ($pos % $indent_width)) : char_visual_width($c);
        my $next = $pos + $cw;
        if ($cw == 0) {
            $out .= $c if $pos >= $from && $pos < $limit;
        } elsif ($next > $from && $pos < $limit) {
            last if $pos >= $limit;
            $out .= $c if $pos >= $from && $next <= $limit;
        }
        $pos = $next;
        last if $pos >= $limit;
    }
    return $out;
}

sub caddstr {
    my ($y, $x, $text) = @_;
    my $bytes = defined($text) ? "$text" : '';
    utf8::encode($bytes) if utf8::is_utf8($bytes);
    addstr($y, $x + $x_off, $bytes) if length $bytes;
}

sub expanded_line {
    my ($s) = @_;
    my $key = $indent_width . "\0" . $s;
    return $expanded_line_cache{$key} if exists $expanded_line_cache{$key};
    my $out = '';
    my $col = 0;
    for my $c (split //, $s) {
        if ($c eq "\t") {
            my $n = $indent_width - ($col % $indent_width);
            $out .= ' ' x $n; $col += $n;
        } else { $out .= $c; $col += char_visual_width($c); }
    }
    $expanded_line_cache{$key} = $out;
    return $out;
}

sub cursor_visual_x {
    my ($row, $logical) = @_;
    my $columns = visual_columns($lines[$row]);
    return $columns->[$logical] // $columns->[-1];
}

sub ensure_horizontal_visible {
    if ($soft_wrap) {
        $hscroll = 0;
        return;
    }
    my $avail = text_view_width();
    my $vx = cursor_visual_x($cur_y, $cur_x);
    $hscroll = $vx if $vx < $hscroll;
    $hscroll = $vx - $avail + 1 if $vx >= $hscroll + $avail;
    $hscroll = 0 if $hscroll < 0;
}

sub draw_screen {
    # Recalcular antes de dibujar: al cambiar de línea, la línea nueva puede
    # ser más corta que el desplazamiento horizontal anterior.
    normalize_bookmarks();
    clamp_cursor();
    ensure_visible();
    ensure_horizontal_visible();
    $x_off = 0;
    @overlay = ();
    $panel_focus = 0 unless panel_width();
    erase();
    my $pw = panel_width();
    draw_panel();
    my $visible_lines = text_view_height();
    my $gw = gutter_width();
    my ($sy1, $sx1, $sy2, $sx2) = $selecting ? selection_range() : ();

    my $guides_now = guides_active();       # una sola vez por pantalla
    my ($syn_active, %syn_marks, $syn_word) = (0);
    if (Syn::enabled() && @display_rows) {
        my $vi0 = $scroll < $#display_rows ? $scroll : $#display_rows;
        my $vi1 = $scroll + $visible_lines - 1; $vi1 = $#display_rows if $vi1 > $#display_rows;
        if (Syn::begin_frame(\@lines, $filename, $display_rows[$vi0][0], $display_rows[$vi1][0])) {
            $syn_active = 1;
            %syn_marks = Syn::match_marks($cur_y, $cur_x);
            $syn_word = ($Syn::OPT{wordhl} && !$selecting) ? Syn::word_at($cur_y, $cur_x) : '';
        }
    } else { $Syn::CUR = undef; $Syn::CUR_PROF = undef; }
    $x_off = $pw;       # el texto se dibuja a la derecha del panel
    for my $i (0 .. $visible_lines - 1) {
        my $entry = $display_rows[$i + $scroll];
        last unless $entry;
        my ($row, $row_end, $is_foldable, $is_folded, $wrap_start) = @$entry;
        $wrap_start //= 0;
        my $logical_line = $lines[$row];
        my $line = expanded_line($logical_line);
        $line .= " ... } [" . ($row_end - $row + 1) . "]" if $is_folded;

        if ($gw > 0) {
            my $gattr = ($syn_active && $Syn::OPT{cursorline} && $row == $cur_y) ? A_BOLD : A_DIM;
            attron($gattr);
            my $marker = $is_folded ? $EG{closed} : ($is_foldable ? $EG{open} : " ");
            my $bookmark = exists($bookmarks{$row}) ? $EG{bookmark} : " ";
            if ($is_folded && $bookmark eq " ") {
                $bookmark = $EG{bookmark} if grep { exists $bookmarks{$_} } ($row .. $row_end);
            }
            caddstr($i, 0, $marker);
            caddstr($i, 1, $bookmark);
            caddstr($i, 2, sprintf("%*d ", $gw - 3, $row + 1));
            attroff($gattr);
        }

        my $avail = text_view_width();
        my $line_width = visual_width($line);
        my $line_offset = $soft_wrap ? $wrap_start : $hscroll;
        if (!$soft_wrap && $line_width > 0 && $line_offset >= $line_width) {
            $line_offset = $line_width - 1;
        }
        my $display = $avail > 0 && $line_offset < $line_width
            ? visual_slice($line, $line_offset, $avail) : '';
        my $syn_cl = ($syn_active && $Syn::OPT{cursorline} && $row == $cur_y && !$selecting) ? 1 : 0;
        my $syn_drawn = 0;
        if ($syn_active && !$is_folded && $avail > 0 && ($line_offset < $line_width || $syn_cl)) {
            my $syn_sel;
            if ($selecting && $row >= $sy1 && $row <= $sy2) {
                my $cs = ($row == $sy1) ? visual_width(substr($logical_line, 0, $sx1)) : 0;
                my $ce = ($row == $sy2) ? visual_width(substr($logical_line, 0, $sx2)) : $line_width;
                $syn_sel = [$cs, $ce] if $ce > $cs;
            }
            Syn::Render::draw_line({
                y => $i, x => $gw, text => $logical_line, runs => Syn::runs($row),
                offset => $line_offset, avail => $avail, tabw => $indent_width,
                put => \&caddstr, cl => $syn_cl, marks => $syn_marks{$row}, sel => $syn_sel,
                word => $syn_word, wskip => ($row == $cur_y ? [$cur_x] : undef),
                trail => $Syn::OPT{trailing}, cur => ($row == $cur_y ? 1 : 0),
            });
            $syn_drawn = 1;
        } else {
            caddstr($i, $gw, $display);
        }

        if (!$is_folded && $guides_now && $avail > 0) {
            my $lws_len = effective_indent($row);
            my $is_json = $filename =~ /\.json$/i;
            # En JSON la guía ocupa la primera columna del margen de cada
            # nivel (la columna que ya contiene un espacio), no la columna
            # donde comienza la comilla o el primer carácter del valor.
            my $guide_start = $is_json ? 0 : $indent_width;
            my $guide_limit = $is_json ? $lws_len - 1 : $lws_len - 1;
            for (my $col = $guide_start; $col <= $guide_limit; $col += $indent_width) {
                my $is_active = ($row == $cur_y && $col + $indent_width >= $lws_len);
                my $screen_col = $gw + $col - $hscroll;
                next if $col < $hscroll || $screen_col < $gw || $screen_col + $x_off >= $max_x - 1;

                my $level = $is_json
                    ? int($col / $indent_width)
                    : int($col / $indent_width) - 1;
                if ($indent_colors_enabled && @indent_color_pairs) {
                    my $pair = $indent_color_pairs[$level % @indent_color_pairs];
                    my $gp = $pair;
                    if ($syn_active && $Syn::OPT{cursorline} && $row == $cur_y && !$selecting && @indent_color_fg) {
                        my $cp = Syn::Render::cursorline_pair($indent_color_fg[$level % @indent_color_fg]);
                        $gp = $cp if $cp;
                    }
                    attron(COLOR_PAIR($gp));
                    attron(A_BOLD) if $is_active;
                    caddstr($i, $screen_col, $guide_char);
                    attroff(A_BOLD) if $is_active;
                    attroff(COLOR_PAIR($gp));
                } else {
                    attron($is_active ? A_BOLD : A_DIM);
                    caddstr($i, $screen_col, $guide_char);
                    attroff($is_active ? A_BOLD : A_DIM);
                }
            }
        }

        if (!$is_folded && !$syn_drawn && $selecting && $row >= $sy1 && $row <= $sy2) {
            my $col_start = ($row == $sy1)
                ? visual_width(substr($logical_line, 0, $sx1)) : 0;
            my $col_end   = ($row == $sy2)
                ? visual_width(substr($logical_line, 0, $sx2)) : length($line);
            $col_start = 0 if $col_start < 0;
            $col_end   = 0 if $col_end < 0;
            $col_start = $line_width if $col_start > $line_width;
            $col_end   = $line_width if $col_end > $line_width;
            if ($col_end > $col_start) {
                attron(A_REVERSE);
                my $a = $col_start - $hscroll;
                my $b = $col_end - $hscroll;
                $a = 0 if $a < 0; $b = $avail if $b > $avail;
                my $span = $b - $a;
                my $display_width = visual_width($display);
                $span = $display_width - $a if $a + $span > $display_width;
                caddstr($i, $gw + $a, visual_slice($display, $a, $span))
                    if $span > 0 && $a < $display_width;
                attroff(A_REVERSE);
            }
        }
    }

    $x_off = 0;
    # Scrollbar vertical: la pista ocupa exactamente el área de texto.
    my $track_h = $visible_lines;
    my $visible_count = scalar(@display_rows);
    my $max_vscroll = $visible_count - $track_h;
    $max_vscroll = 0 if $max_vscroll < 0;
    $scroll = $max_vscroll if $scroll > $max_vscroll;
    my $thumb_h = $visible_count > 0
        ? int(($track_h * $track_h + $visible_count - 1) / $visible_count) : $track_h;
    $thumb_h = 1 if $thumb_h < 1;
    $thumb_h = $track_h if $thumb_h > $track_h;
    my $thumb_y = $max_vscroll
        ? int($scroll * ($track_h - $thumb_h) / $max_vscroll) : 0;
    $thumb_y = 0 if $thumb_y < 0;
    $thumb_y = $track_h - $thumb_h if $thumb_y + $thumb_h > $track_h;
    for my $y (0 .. $track_h - 1) {
        my $inside = $max_vscroll > 0
            && $y >= $thumb_y && $y < $thumb_y + $thumb_h;
        attron($inside ? A_REVERSE : A_DIM);
        caddstr($y, $max_x - 1, $inside ? "#" : ".");
        attroff($inside ? A_REVERSE : A_DIM);
    }

    # Scrollbar horizontal: representa el ancho visual de la línea activa.
    my $track_w = text_view_width();
    my $line_visual_width = visual_width(expanded_line($lines[$cur_y]));
    my $max_hscroll = $line_visual_width - $track_w;
    $max_hscroll = 0 if $max_hscroll < 0;
    $hscroll = $max_hscroll if $hscroll > $max_hscroll;
    my $thumb_w = $line_visual_width > 0
        ? int(($track_w * $track_w + $line_visual_width - 1) / $line_visual_width)
        : $track_w;
    $thumb_w = 1 if $thumb_w < 1;
    $thumb_w = $track_w if $thumb_w > $track_w;
    my $thumb_x = $max_hscroll
        ? int($hscroll * ($track_w - $thumb_w) / $max_hscroll) : 0;
    $thumb_x = 0 if $thumb_x < 0;
    $thumb_x = $track_w - $thumb_w if $thumb_x + $thumb_w > $track_w;
    attron(A_DIM);
    caddstr($visible_lines, $pw + $gw, "." x $track_w);
    attroff(A_DIM);
    if ($max_hscroll > 0) {
        attron(A_REVERSE);
        caddstr($visible_lines, $pw + $gw + $thumb_x, "=" x $thumb_w);
        attroff(A_REVERSE);
    }

    attron(A_REVERSE);
    my $name = $filename || "[Sin nombre]";
    my $mark = $dirty ? "*" : "";
    my $sel  = $selecting ? " [SEL]" : "";
    my ($ext) = $name =~ /\.([^.\/]+)$/;
    $ext = $ext ? uc($ext) : "TXT";
    $ext .= "/" . $Syn::CUR_PROF->{name} if $syn_active && $Syn::CUR_PROF && lc($ext) ne $Syn::CUR_PROF->{name};
    my $line_chars = length($lines[$cur_y]);
    my $line_cols  = visual_width(expanded_line($lines[$cur_y]));
    my $indent_cols = effective_indent($cur_y);
    my $indent_level = $indent_width ? int($indent_cols / $indent_width) : 0;
    my $tab_total = @tabs ? scalar(@tabs) : 1;
    my $state = $readonly ? "RO" : ($recovery_loaded ? "REC" : ($dirty ? "MOD" : "OK"));
    my $vmax = scalar(@display_rows) - text_view_height();
    $vmax = 0 if $vmax < 0;
    my $hmax = $line_cols - text_view_width();
    $hmax = 0 if $hmax < 0;
    my $selection_info = $selecting ? " SEL" : "";
    my $clipboard_count = scalar(@clipboard_lines);
    my $info = sprintf(
        " TAB:%d/%d  %s%s%s  [UTF8] [%s] [%s]  L:%d/%d C:%d  Len:%d/%d  Ind:%d Tab:%d  V:%d/%d H:%d/%d  View:%dx%d  Fold:%d/%d BM:%d  U:%d R:%d Clip:%d%s ",
        $tab_index + 1, $tab_total, $name, $mark, $sel, $state, $ext, $cur_y + 1, scalar(@lines), $cur_x + 1,
        $line_chars, $line_cols, $indent_level, $indent_width,
        $scroll, $vmax, $hscroll, $hmax, text_view_width(), text_view_height(),
        scalar(keys %folded_blocks), scalar(@display_rows), scalar(keys %bookmarks), scalar(@undo_stack),
        scalar(@redo_stack), $clipboard_count, $selection_info
    );
    $info .= (" " x ($max_x - length($info))) if length($info) < $max_x;
    attroff(A_REVERSE);
    row_put($max_y - 3, $panel_raw ? row_fit($info) : substr($info, 0, $max_x - 1), 1);

    my $help = I18n::t(" F1 Ayuda | Ctrl+S Guardar | Ctrl+F Buscar | Ctrl+A Todo | Ctrl+C/X/U Copiar/Cortar/Pegar | Ctrl+Q Salir | $panel_key_name Archivos ");
    attron(A_REVERSE);
    caddstr($max_y - 2, 0, substr($help . (" " x $max_x), 0, $max_x - 1));
    attroff(A_REVERSE);

    remember_status();
    my $kind = $status_msg ? status_kind($status_msg) : 'IDLE';
    my $message = $status_msg
        ? sprintf(" [%s #%d] %s ", $kind, $status_sequence, I18n::t($status_msg))
        : sprintf(" [IDLE] %s ", I18n::t(sprintf("Listo | mensajes:%d", scalar(@status_history))));
    row_put($max_y - 1,
        $panel_raw ? row_fit($message) : substr($message . (" " x $max_x), 0, $max_x - 1),
        $status_msg ? 2 : 4);

    ensure_horizontal_visible();
    my $vx = cursor_visual_x($cur_y, $cur_x) - $hscroll;
    $vx = 0 if $vx < 0;
    my $cursor_row = current_display_index() - $scroll;
    if ($soft_wrap) {
        my $avail = text_view_width();
        my $cx = cursor_visual_x($cur_y, $cur_x);
        $cursor_row += int($cx / ($avail || 1));
    }
    $cursor_row = 0 if $cursor_row < 0;
    $cursor_row = $visible_lines - 1 if $cursor_row >= $visible_lines;
    if ($panel_focus && $pw) {
        # El foco esta en el panel: ocultar el cursor del texto.
        if (!defined $panel_cursor_prev) {
            my $old = eval { curs_set(0) };
            $panel_cursor_prev = (defined($old) && $old =~ /^\d+$/) ? $old : 1;
        }
        move(1 + $panel_sel - $panel_scroll, 0);
    } else {
        if (defined $panel_cursor_prev) {
            eval { curs_set($panel_cursor_prev) };
            undef $panel_cursor_prev;
        }
        move($cursor_row, $vx + $gw + $pw);
    }
    refresh();
    overlay_flush();
}

sub confirm_quit {
    # Tambien cuentan las demas pestanas con cambios sin guardar.
    my @other_dirty = grep { $_ != $tab_index && $tabs[$_] && $tabs[$_]{dirty} } 0 .. $#tabs;
    return 1 unless $dirty || @other_dirty;
    my $msg = @other_dirty
        ? sprintf("Hay cambios sin guardar (y en %d pestana(s) mas). ¿Salir sin guardar? (s/N): ", scalar(@other_dirty))
        : "Hay cambios sin guardar. ¿Salir sin guardar? (s/N): ";
    my $answer = ask_input($msg);
    my $discard = I18n::yes($answer);
    remove_recovery() if $discard;
    return $discard;
}

offer_recovery();
if ($panel_start_open) { panel_enter(); $panel_focus = 0; }
draw_screen();

my $running = 1;
while ($running) {
    draw_screen();
    $status_msg = "";
    $last_status_rendered = "";
    my $ch = read_key();

    if (!defined $ch) {
        next;
    }
    if ($panel_focus && panel_handle_key($ch)) {
        next;
    }
    if ($ch eq "\0BRACKETED_PASTE") {
        if ($readonly) {
            $status_msg = "Modo solo lectura";
        } else {
            insert_pasted_text($paste_payload);
            $paste_payload = '';
        }
    }
    elsif ($ch eq $panel_key) {
        panel_enter();
    }
    elsif ($readonly && ($ch eq "\cS" || $ch eq "\cR" || $ch eq "\x1f" ||
        $ch eq KEY_BTAB || $ch eq KEY_DC || $ch eq KEY_BACKSPACE ||
        $ch eq chr(127) || $ch eq "\x08" || $ch eq "\n" || $ch eq "\r" ||
        $ch eq KEY_ENTER || $ch eq "\t" || $ch eq "\cD" || $ch eq "\cX" ||
        $ch eq "\cU" || $ch eq "\cK" || $ch eq "\cP" || $ch eq "\cO" ||
        $ch eq KEY_F(2) || $ch eq KEY_F(6) || $ch eq KEY_F(9) ||
        $ch eq KEY_F(10) || $ch eq KEY_F(11) || $ch eq KEY_F(12) ||
        $ch =~ /^\p{Print}$/u)) {
        $status_msg = "Modo solo lectura";
        next;
    }
    elsif ($ch eq KEY_RESIZE) {
        update_dimensions();
    }
    elsif ($ch eq "\cQ") {
        $running = 0 if confirm_quit();
    }
    elsif ($ch eq "\cS") {
        do_save($filename);
    }
    elsif ($ch eq "\cG") {
        do_save("");
    }
    elsif ($ch eq "\cF") {
        do_search();
    }
    elsif ($ch eq "\cR") {
        do_replace();
    }
    elsif ($ch eq KEY_F(3)) {
        find_next();
    }
    elsif ($ch eq "\cL") {
        do_goto_line();
    }
    elsif ($ch eq KEY_F(1)) {
        show_help();
    }
    elsif ($ch eq KEY_F(5)) {
        command_palette();
    }
    elsif ($ch eq "\cN") {
        $show_line_numbers = !$show_line_numbers;
    }
    elsif ($ch eq "\cB") {
        my $was_on = guides_active();                   # solo cambia el archivo actual
        $guides_override{$filename} = $was_on ? 0 : 1;
        $status_msg = $was_on
            ? "Guias de indentacion desactivadas en este archivo"
            : "Guias de indentacion activadas en este archivo";
    }
    elsif ($ch eq "\cZ") {
        do_undo();
    }
    elsif ($ch eq "\cY") {
        do_redo();
    }
    elsif ($ch eq "\x1f") {  # Ctrl+/
        toggle_comment();
    }
    elsif ($ch eq "\x1d") {  # Ctrl+]: ir al delimitador pareja
        match_bracket();
    }
    elsif ($ch eq KEY_BTAB) {  # Shift+Tab
        shift_indent(-1);
    }
    elsif ($ch eq KEY_F(4)) {
        find_prev();
    }
    elsif ($ch eq KEY_F(6)) {
        toggle_bookmark();
    }
    elsif ($ch eq KEY_F(7)) {
        next_bookmark();
    }
    elsif ($ch eq KEY_F(2)) {
        trim_trailing();
    }
    elsif ($ch eq KEY_F(9)) {
        toggle_fold();
    }
    elsif ($ch eq KEY_F(10)) {
        unfold_all();
    }
    elsif ($ch eq KEY_F(11)) {
        fold_top_level();
    }
    elsif ($ch eq KEY_F(12)) {
        fold_all_blocks();
    }
    elsif ($ch eq "\cT") {
        go_top();
    }
    elsif ($ch eq "\cE") {
        go_end();
    }
    elsif ($ch eq "\cK") {
        delete_lines();
    }
    elsif ($ch eq "\cP") {
        move_lines(-1);
    }
    elsif ($ch eq "\cO") {
        move_lines(1);
    }
    elsif ($ch eq "\cW") {
        show_stats();
    }
    elsif ($ch eq "\0") {
        autocomplete_word();
    }
    elsif ($ch eq "\cA") {  # Ctrl+A: seleccionar todo
        select_all();
    }
    elsif ($ch eq "\x1e" || $ch eq KEY_F(8)) {  # Ctrl+6 / F8 (Ctrl+^): marcar/soltar seleccion
        if ($selecting) {
            $selecting = 0;
            $status_msg = "Seleccion cancelada";
        } else {
            $selecting = 1;
            ($sel_anchor_y, $sel_anchor_x) = ($cur_y, $cur_x);
            $status_msg = "Seleccion iniciada: mueve el cursor para extenderla";
        }
    }
    elsif ($ch eq "\x1b") {  # Esc
        if ($selecting) {
            $selecting = 0;
            $status_msg = "Seleccion cancelada";
        }
    }
    elsif ($ch eq "\cD") {  # duplicar linea o bloque seleccionado
        push_undo();
        if ($selecting) {
            my ($y1, undef, $y2, undef) = selection_range();
            my @block = @lines[$y1 .. $y2];
            splice(@lines, $y2 + 1, 0, @block);
            $cur_y = $y2 + 1;
            $selecting = 0;
            $status_msg = "Bloque duplicado";
        } else {
            splice(@lines, $cur_y + 1, 0, $lines[$cur_y]);
            $cur_y++;
            $status_msg = "Linea duplicada";
        }
        $dirty = 1; invalidate_layout();
        ensure_visible();
        ensure_horizontal_visible();
    }
    elsif ($ch eq "\cC") {
        do_copy();
    }
    elsif ($ch eq "\cX") {
        do_cut();
    }
    elsif ($ch eq "\cU") {
        do_paste();
    }
    elsif ($ch eq KEY_UP) {
        move_visible_line(-1);
    }
    elsif ($ch eq KEY_DOWN) {
        move_visible_line(1);
    }
    elsif ($ch eq KEY_LEFT) {
        move_cursor_left();
    }
    elsif ($ch eq KEY_RIGHT) {
        move_cursor_right();
    }
    elsif ($ch eq KEY_HOME) {
        $cur_x = 0;
    }
    elsif ($ch eq KEY_END) {
        $cur_x = length($lines[$cur_y]);
    }
    elsif ($ch eq KEY_PPAGE) {
        my $page = text_view_height();
        refresh_display_rows();
        my $idx = current_display_index() - $page;
        $idx = 0 if $idx < 0;
        $cur_y = $display_rows[$idx][0];
        clamp_cursor();
        ensure_visible();
    }
    elsif ($ch eq KEY_NPAGE) {
        my $page = text_view_height();
        refresh_display_rows();
        my $idx = current_display_index() + $page;
        $idx = $#display_rows if $idx > $#display_rows;
        $cur_y = $display_rows[$idx][0];
        clamp_cursor();
        ensure_visible();
    }
    elsif ($ch eq KEY_DC) {
        reset_completion();
        push_undo();
        if (collapse_selection()) {
            $dirty = 1; invalidate_layout();
        } elsif ($cur_x < length($lines[$cur_y])) {
            substr($lines[$cur_y], $cur_x, 1, '');
            $dirty = 1; invalidate_layout();
        } elsif ($cur_y < $#lines) {
            $lines[$cur_y] .= $lines[$cur_y + 1];
            splice(@lines, $cur_y + 1, 1);
            $dirty = 1; invalidate_layout();
        } else {
            discard_last_undo();
        }
    }
    elsif ($ch eq KEY_BACKSPACE || $ch eq chr(127) || $ch eq "\x08") {
        reset_completion();
        push_undo();
        if (collapse_selection()) {
            $dirty = 1; invalidate_layout();
        } elsif (syn_autopair_backspace()) {
            $dirty = 1; invalidate_layout();
        } elsif ($cur_x > 0) {
            substr($lines[$cur_y], $cur_x - 1, 1, '');
            $cur_x--;
            $dirty = 1; invalidate_layout();
        } elsif ($cur_y > 0) {
            $cur_x = length($lines[$cur_y - 1]);
            $lines[$cur_y - 1] .= $lines[$cur_y];
            splice(@lines, $cur_y, 1);
            $cur_y--;
            $dirty = 1; invalidate_layout();
            ensure_visible();
            ensure_horizontal_visible();
        } else {
            discard_last_undo();
        }
    }
    elsif ($ch eq "\n" || $ch eq "\r" || $ch eq KEY_ENTER) {
        reset_completion();
        push_undo();
        collapse_selection();
        my ($indent) = $lines[$cur_y] =~ /^(\s*)/;
        my $rest = substr($lines[$cur_y], $cur_x);
        my $between = syn_between_pair($lines[$cur_y], $cur_x);
        $lines[$cur_y] = substr($lines[$cur_y], 0, $cur_x);
        if ($between) {       # {|}  ->  bloque con la llave de cierre en su propia linea
            my $mid = $indent . (' ' x $indent_width);
            splice(@lines, $cur_y + 1, 0, $mid, $indent . $rest);
            $cur_y++;
            $cur_x = length($mid);
        } else {
            splice(@lines, $cur_y + 1, 0, $indent . $rest);
            $cur_y++;
            $cur_x = length($indent);
        }
        $dirty = 1; invalidate_layout();
        ensure_visible();
        ensure_horizontal_visible();
    }
    elsif ($ch eq "\t") {
        reset_completion();
        my ($ty1, $ty2) = sel_rows();
        if ($selecting && $ty1 != $ty2) {
            shift_indent(1);
            next;
        }
        push_undo();
        collapse_selection();
        my $spaces = " " x $indent_width;
        substr($lines[$cur_y], $cur_x, 0, $spaces);
        $cur_x += length($spaces);
        $dirty = 1; invalidate_layout();
    }
    elsif ($ch =~ /^\p{Print}$/u) {
        reset_completion();
        push_undo();
        my $had_sel = $selecting;
        collapse_selection();
        unless (!$had_sel && syn_autopair_insert($ch)) {
            substr($lines[$cur_y], $cur_x, 0, $ch);
            $cur_x++;
        }
        $dirty = 1; invalidate_layout();
    }
    maybe_autosave() if $running;
    ensure_horizontal_visible();
}

END {
    eval { print STDOUT "\e[?2004l" if $bracketed_paste; };
    eval { endwin() };
}

print STDOUT "\e[?2004l" if $bracketed_paste;
endwin();
