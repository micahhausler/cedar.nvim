if exists('b:current_syntax')
  finish
endif

" Later matches win at the same position, so context-specific ones come last.
syn match cedarschemaKeyword /\<\%(namespace\|entity\|action\|type\)\ze\s\+[[:alpha:]_"]/
syn match cedarschemaKeyword /\<\%(in\|tags\)\>/
syn match cedarschemaKeyword /\<enum\ze\s*\[/
syn match cedarschemaKeyword /\<appliesTo\ze\s*{/
syn match cedarschemaBuiltin /\%([:=<]\s*\|\<tags\s\+\)\@<=\%(__cedar::\)\?\%(Bool\|Boolean\|Long\|String\|Set\|ipaddr\|decimal\|datetime\|duration\)\>/
syn match cedarschemaName /\%(\<\%(namespace\|entity\|type\)\s\+\)\@<=\h\w*\%(::\h\w*\)*/
syn match cedarschemaKey /\<\h\w*\ze\s*?\?\s*::\@!/
syn match cedarschemaAppliesTo /\<\%(principal\|resource\|context\)\ze\s*::\@!/
syn match cedarschemaAnnotation /@\s*\h\w*/
syn match cedarschemaEscape /\\\%(u{\x\{1,6}}\|x\x\x\|.\)/ contained
syn region cedarschemaString start=/"/ skip=/\\./ end=/"/ contains=cedarschemaEscape
syn match cedarschemaKey /"\%(\\.\|[^"\\]\)*"\ze\s*?\?\s*::\@!/ contains=cedarschemaEscape
syn match cedarschemaComment +//.*+ contains=cedarschemaTodo,@Spell
syn keyword cedarschemaTodo TODO FIXME XXX NOTE contained

hi def link cedarschemaKeyword Keyword
hi def link cedarschemaBuiltin Type
hi def link cedarschemaName Type
hi def link cedarschemaKey Identifier
hi def link cedarschemaAppliesTo Special
hi def link cedarschemaAnnotation PreProc
hi def link cedarschemaEscape SpecialChar
hi def link cedarschemaString String
hi def link cedarschemaComment Comment
hi def link cedarschemaTodo Todo

let b:current_syntax = 'cedarschema'
