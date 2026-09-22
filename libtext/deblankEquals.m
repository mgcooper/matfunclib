function deblankEquals(varargin)
   %DEBLANKEQUALS remove all but one blank surrounding equals signs
   %
   % Select text from the editor and run this function to replace equals sign
   % You may add a shortcut to this function in the Matlab toolbar
   %
   % With no selection the whole file is formatted. Char literals, string
   % literals and comments keep their text. CRLF line endings become LF.
   %
   % Matt Cooper, modifed based on alignEquals by Alessandro Masullo - 2014

   % Get the selected text in the active editor
   aed = matlab.desktop.editor.getActive;
   if isempty(aed)
      error('deblankEquals:noActiveDocument', ...
         'Open a file in the MATLAB editor before you call deblankEquals.')
   end
   sel = aed.Selection;

   % A selection whose start position equals its end position is a caret with
   % no highlighted text. This is what the editor reports when you call the
   % function from the command window. Format the whole file in that case, and
   % put the caret back afterwards instead of selecting the file.
   caretOnly = isequal(sel(1:2), sel(3:4));
   if caretOnly
      [lastLine, lastColumn] = matlab.desktop.editor.indexToPositionInLine( ...
         aed, numel(aed.Text));
      caret = sel;
      sel = [1, 1, lastLine, lastColumn];
   end

   startSel = matlab.desktop.editor.positionInLineToIndex(aed, sel(1), sel(2));
   endSel = matlab.desktop.editor.positionInLineToIndex(aed, sel(3), sel(4));

   allText = aed.Text;
   PreText = allText(1:startSel-1);
   PosText = allText(endSel+1:end);

   % Selected text
   SelText = allText(startSel:min(endSel,numel(allText)));

   % Split selected text in lines
   Lines = strsplit(SelText,newline,'CollapseDelimiters',false);

   % Text parsing
   for n = 1:numel(Lines)
      % A CRLF file leaves \r at the end of each line after the split on \n.
      % Drop it, so the rewritten lines end in LF.
      Lines{n} = regexprep(Lines{n}, '\r$', '');

      % Check if contains equals
      if ~isempty(strfind(Lines{n},'='))
         Lines{n} = deblankLine(Lines{n});
      end
   end

   % Align the text. strjoin puts one newline between lines and adds none at
   % the end, which keeps the selected region the same length in lines.
   newLines = strjoin(Lines, newline);

   % Replace the text
   aed.Text = [PreText newLines PosText];

   % Re-select the text. A whole-file run had no selection to restore, so it
   % restores the caret. Its line and column stay valid because the rewrite
   % changes no line count.
   if caretOnly
      sel = caret;
   else
      [sel(3), sel(4)] = matlab.desktop.editor.indexToPositionInLine( ...
         aed, numel([PreText newLines]));
   end
   aed.Selection = sel;
end

function line = deblankLine(line)
   %DEBLANKLINE Put one blank on each side of the equals signs of one line.
   %
   % Char literals, string literals and the trailing comment keep their text,
   % so a curve name such as "SSA=" or a label such as 'n = 1' stays as it is.
   % A quote that follows a word character, a closing bracket, a dot or a quote
   % is a transpose, not the start of a char literal.

   % Split the line into the code and the protected parts between it.
   protected = ['(?<![\w\)\]\}\.''])''(?:[^''\n]|'''')*''|' ...
      '"(?:[^"\n]|"")*"|%.*$'];
   [code, kept] = regexp(line, protected, 'split', 'match');

   % Remove the spaces before and after each equal sign of the code. The
   % pattern handles expressions containing = signs. The second pass fixes the
   % replacement of == with =  =.
   for k = 1:numel(code)
      code{k} = regexprep(code{k}, '\s*(~=|=|==|>=|<=)\s*', ' $1 ');
      code{k} = regexprep(code{k}, '=  =', '==');
   end

   % Interleave the code and the protected parts in their original order.
   % Tried to do ... continuataions but not worth the hassle since
   % sometimes they start lines
   kept{end+1} = '';
   line = strjoin(reshape([code; kept], 1, []), '');
end
