if exists('b:current_syntax')
  finish
endif

" Later matches win at the same position, so context-specific ones come last.
syn match cedarOperator /&&\|||\|[=!<>]=\|[-+*<>!]/
syn match cedarWordOperator /\<\%(in\|like\|has\|is\)\>/
syn match cedarNumber /\<\d\+\>/
syn match cedarBoolean /\<\%(true\|false\)\>/
syn match cedarConditional /\<\%(if\|then\|else\)\>/
syn match cedarKeyword /\<\%(permit\|forbid\|when\|unless\)\>/
syn match cedarVariable /\<\%(principal\|action\|resource\|context\)\>/
syn match cedarSlot /?\%(principal\|resource\)\>/
syn match cedarExtension /\<\%(ip\|decimal\|datetime\|duration\)\ze\s*(/
syn match cedarKey /\<\h\w*\ze\s*::\@!/
syn match cedarType /\<\h\w*\%(\s*::\s*\h\w*\)*\ze\s*::\s*"/
syn match cedarType /\%(\<is\s\+\)\@<=\h\w*\%(\s*::\s*\h\w*\)*/
syn match cedarMember /\.\s*\h\w*/
syn match cedarMethodCall /\.\s*\h\w*\ze\s*(/ contains=cedarMethod
syn match cedarMethod /\h\w*/ contained
syn match cedarAnnotation /@\s*\h\w*/
syn match cedarEscape /\\\%(u{\x\{1,6}}\|x\x\x\|.\)/ contained
syn region cedarString start=/"/ skip=/\\./ end=/"/ contains=cedarEscape
syn match cedarComment +//.*+ contains=cedarTodo,@Spell
syn keyword cedarTodo TODO FIXME XXX NOTE contained

hi def link cedarOperator Operator
hi def link cedarWordOperator Operator
hi def link cedarNumber Number
hi def link cedarBoolean Boolean
hi def link cedarConditional Conditional
hi def link cedarKeyword Keyword
hi def link cedarVariable Identifier
hi def link cedarSlot Special
hi def link cedarExtension Function
hi def link cedarType Type
hi def link cedarMethod Function
hi def link cedarAnnotation PreProc
hi def link cedarEscape SpecialChar
hi def link cedarString String
hi def link cedarComment Comment
hi def link cedarTodo Todo

let b:current_syntax = 'cedar'
