function [pkgname, withplus] = mpackagename()
   %MPACKAGENAME Return the package namespace name.
   %
   %  [PKGNAME, WITHPLUS] = MPACKAGENAME() Returns the package name and the
   %  package name preceded by a plus sign, both as a char.
   %
   % See also: mpackagefolders

   % Share package discovery with toolboxpath so nested tooling stays aligned.
   [~, withplus] = toolboxpath();
   pkgname = withplus(2:end);
end
