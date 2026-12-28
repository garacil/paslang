#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the portable oracle fixture from Go 1.27.5. See LICENSE-GO.

Use a local Go source tree. Read the actual table definitions, including
the calculated limits, and ask regexp about observable matches, captures,
templates and splits. No comparison depends on Go's internal tree dump.
"""
import gzip
import os
from pathlib import Path
import random
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GO = Path(os.environ.get('REGEXP_GO_SOURCE', ROOT / 'golang'))
RX = GO / 'src/regexp'


def cases(tmp):
    source = '''package main
import ("fmt"; "regexp"; "strings"; "bufio"; "os"; "unicode"; "strconv")
func mkCharClass(f func(rune)bool)string{return ""}
var isUpperFold=unicode.IsUpper
type parseTest struct{Regexp,Dump string}
type FindTest struct{pat,text string;max int;matches [][]int}
func build(n int,x ...int)[][]int{return nil}
'''
    for name in ['syntax/parse', 'syntax/prog', 'syntax/simplify', 'find']:
        data = (RX / (name+'_test.go')).read_text()
        for block in re.findall(r'(?ms)^var \w+ = \[\].*?^\}$', data):
            if not block.startswith('var opNames'):
                source += block + '\n'
    source += r'''
var out=bufio.NewWriter(os.Stdout)
func pair(pat,s string){fmt.Fprintf(out,"%x\n%x\n%x\n",pat,s,"<$1:$0:$$:$name>")}
func exercise(pat string){
 pair(pat,"")
 if len(pat)<1024 {pair(pat,"abcABD09_ \tKÁΔ•😀\naaaab.com\xff")}
}
func main(){
 defer out.Flush()
 in:=bufio.NewScanner(os.Stdin)
 var texts []string
 var pat string
 i:=0
 reading:=false
 for in.Scan(){
  line:=in.Text()
  switch{
  case line=="strings": texts=nil;reading=true
  case line=="regexps": reading=false
  case line[0]=='"':
   value,err:=strconv.Unquote(line);if err!=nil{panic(err)}
   if reading{texts=append(texts,value)}else{pat=value;i=0}
  case line[0]=='-' || (line[0]>='0'&&line[0]<='9'):
   pair(pat,texts[i])
   pair("\\A(?:"+pat+")\\z",texts[i])
   i++
  }
 }
 if in.Err()!=nil{panic(in.Err())}
 for _,t:=range parseTests{exercise("(?ms)"+t.Regexp)}
 for _,t:=range foldcaseTests{exercise("(?i)"+t.Regexp)}
 for _,t:=range literalTests{exercise(regexp.QuoteMeta(t.Regexp))}
 for _,t:=range matchnlTests{exercise("(?s)"+t.Regexp)}
 for _,t:=range nomatchnlTests{exercise(t.Regexp)}
 for _,t:=range stringTests{exercise(t.re);exercise(t.out)}
 for _,t:=range simplifyTests{exercise("(?ms)"+t.Regexp);exercise(t.Simple)}
 for _,t:=range compileTests{exercise(t.Regexp)}
 for _,t:=range invalidRegexps{exercise(t)}
 for _,t:=range onlyPerl{exercise(t)}
 for _,t:=range onlyPOSIX{exercise(t)}
 for _,t:=range findTests{pair(t.pat,t.text)}
}
'''
    code = tmp / 'tables.go'
    code.write_text(source)
    raw = subprocess.check_output(['go', 'run', code],
                                  input=(RX / 'testdata/re2-search.txt').read_bytes())
    for item in re.findall(r'(?m)^\s*\{([^,]+), (?:true|false|\d+)\},',
                           (RX / 'syntax/regexp_test.go').read_text()):
        if item.startswith(chr(96)):
            pat = item[1:-1].encode().hex()
            raw += (pat + '\n41626b3031\n2431\n').encode()
    for item in re.findall(r're: `([^`]+)`', (RX / 'syntax/regexp_test.go').read_text()):
        raw += (item.encode().hex() + '\n41626b3031\n2431\n').encode()
    return raw


def vectors(seed, count):
    """False candidates, common initials, all word and vector boundaries."""
    rng = random.Random(seed)
    alphabet = 'abcde'
    for i in range(count):
        arms, examples = [], []
        for _ in range(1+i % 3):
            n = rng.choice([2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 23, 24, 25, 32, 127, 128, 129])
            prefix = ''.join(rng.choices(alphabet, k=n))
            if rng.randrange(2):
                start = rng.randrange(97, 122)
                end = rng.randrange(start+1, 123)
                arms.append(prefix + f'[{chr(start)}-{chr(end)}][0-9]')
                examples.append(prefix + chr(rng.randint(start, end)) + '7')
            else:
                arms.append(prefix)
                examples.append(prefix)
        hit = rng.choice(examples)
        pos = rng.randrange(1, len(hit))
        miss = hit[:pos] + '!' + hit[pos+1:]
        text = rng.randbytes(rng.randrange(100)) + miss.encode()
        if rng.randrange(4):
            text += hit.encode()
        text += rng.randbytes(rng.randrange(40))
        for value in ('|'.join(arms).encode(), text, b'[$0]'):
            yield value.hex().encode() + b'\n'


def headers():
    for n in range(1, 131):
        for end in ('', '$'):
            pattern = r'^([a-z]){' + str(n) + r'}()([A-Z]){0}' + end
            for text in ['x'*n, 'x'*n+'extra text here', 'x'*(n-1), 'x'*(n-1)+'0',
                         '0'+'x'*n, 'x'*(n//2)+'•'+'x'*(n-1-n//2)]:
                for value in (pattern, text, '$1|$2|$3'):
                    yield value.encode().hex().encode() + b'\n'


def regression():
    for pattern, text in [
            ('(go|lang)+', 'golanggo!'),
            (r'^([A-Z][a-z]{2}) (\d{2}) (\d{2}:\d{2}:\d{2}) ', 'Dec 28 00:01:02 api-17'),
            (r'^(?:()([a-z]){3}){2}$', 'abcdef'),
            (r'^([a-z]){2}(\d{2})$', 'ab02'),
            (r'^([a-z]){2}(\d{2})$', 'ab02!'),
            (r'(?is)^[-*•]\s+(?:ticket|issue):()(?P<name>\d{1,4})(x)?(.+?)fin$', '• Ticket:32\nfin'),
            (r'(?i)\b\w+\s+á\p{Greek}', 'Ab_3 Áδ'),
            (r'(?:(?:a{100})*){100}', 'a'),
            (r'(?:(?:a{100}){0,}){100}', 'a'),
            (r'(?:(?:a{100}){0}){100}', 'a'),
            ('(a.*z)|(a)', 'a'*256),
            ('(a.*?z|a+?)', 'a'*150+'za'*12+'a'*120),
            ('(a.*z)|()', 'a'*120),
            (r'(?s)^(.*?)(?:\s|$)', '😀🌍\n.'),
            ('abc|abcdef|abcde', 'abcdef'*20),
            ('[-*•]', '•😀é'),
            ('(?i)k', 'KKk')]:
        for value in (pattern, text, '$1|$2|$name|$$'):
            yield value.encode().hex().encode() + b'\n'


def fuzz(seed, count):
    rng = random.Random(seed)
    choose = rng.choice
    def pattern(depth):
        terms = ['a', 'b', '.', 'a?', '[^b]', '[ab]', '[[:word:]]', 'Á', '•',
                 r'\d', r'\b', r'\B', r'\w', r'\s', r'[\W.]', '^', '$', '']
        if not depth:
            return choose(terms)
        left = pattern(depth-1)
        op = rng.randrange(6)
        if op == 0:
            return left + '|' + pattern(depth-1)
        if op == 1:
            return left + pattern(depth-1)
        return '(' + choose(['', '?:', '?i:', '?s:', '?P<name>', '?m:', '?U:']) + left + ')' + choose(
            ['*', '', '*?', '+?', '?', '??', '+', '{0}', '{2,3}?', '{0,2}', '{1,}'])
    for _ in range(count):
        pat = pattern(rng.randint(1, 4))
        if rng.randrange(7) == 0:
            pat = ''.join(choose('ab.+?*()[]{}|^$\\:i012-') for _ in range(rng.randrange(16)))
        txt = ''.join(choose('aaaaabb1 _\nÁá•😀') for _ in range(rng.randrange(24)))
        tpl = choose(['$0', '$1x$2', '$name', '$'+'{1}€$$$0', '$01-$3$$', 'é$1$á', '', '$'+'{abc'])
        for value in (pat, txt, tpl):
            yield value.encode().hex().encode() + b'\n'


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as work:
        if len(sys.argv) > 1:
            requests = b''.join(fuzz(int(sys.argv[1]), int(sys.argv[2])))
        else:
            requests = cases(Path(work)) + b''.join(regression())
            requests += b''.join(headers())
            requests += b''.join(vectors(664, 512)) + b''.join(fuzz(664, 1024))
        answers = subprocess.check_output(['go', 'run', ROOT/'scripts/regexpr_oracle.go'], input=requests)
        assert requests.count(b'\n') == 3*answers.count(b'\n')
        for ext, data in [('in', requests), ('out', answers)]:
            Path('regexprmodel.'+ext+'.gz').write_bytes(gzip.compress(data, mtime=0))
        print(answers.count(b'\n'), 'cases')
