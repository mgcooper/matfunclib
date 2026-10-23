function [fullpath, namespace] = toolboxpath(varargin)
   %TOOLBOXPATH Return the folder containing this tooling's outer package.
   % Optional path components are appended with fullfile.
   % The second output names the outer package folder, including its + prefix.

   % Follow package ancestors so extra package levels do not change the root.
   folder = fileparts(mfilename('fullpath'));
   namespace = '';
   while true
      [parent, name] = fileparts(folder);
      if startsWith(name, '+')
         namespace = name;
      elseif ~isempty(namespace)
         fullpath = fullfile(folder, varargin{:});
         return
      end
      if strcmp(folder, parent)
         error('toolboxpath:packageNotFound', ...
            'The tooling must reside inside a MATLAB package.')
      end
      folder = parent;
   end
end
