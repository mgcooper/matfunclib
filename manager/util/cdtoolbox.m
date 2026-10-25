function cdtoolbox(tbname)
   %CDTOOLBOX Visit a registered toolbox and retain the previous folder.
   % Record navigation only after cd succeeds, matching cdproject and goto.
   previous = pwd;
   cd(gettbsourcepath(tbname));
   setenv('OLD_CWD', previous);
end
