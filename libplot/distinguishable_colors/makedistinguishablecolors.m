function colors = makedistinguishablecolors(N)
   %MAKEDISTINGUISHABLECOLORS Supply optional colors against a white background.
   %
   % Keep this helper with distinguishable_colors, colorspace and their license.
   % Ordinary defaultcolors consumers do not need this optional folder.

   arguments
      N (1, 1) double {mustBeInteger, mustBePositive, mustBeFinite}
   end

   % Name a missing provider before entering its color-selection algorithm.
   if isempty(which('distinguishable_colors'))
      error('matfunclib:defaultcolors:missingProvider', ...
         'The distinguishable palette requires distinguishable_colors.');
   end

   % Use the original conversion when available. Other provider failures must
   % propagate; an unrelated algorithm error must not become fallback output.
   if ~isempty(which('makecform')) && ~isempty(which('applycform'))
      colors = distinguishable_colors(N, 'w');
   else
      if isempty(which('colorspace'))
         error('matfunclib:defaultcolors:missingProvider', ...
            ['The distinguishable palette requires colorspace when ' ...
            'makecform or applycform is unavailable.']);
      end

      % The colors are distinguishable relative to the white background. Use
      % the existing custom conversion when Image Processing Toolbox is absent.
      conversion = @(x) colorspace('RGB->Lab', x);
      colors = distinguishable_colors(N, 'w', conversion);
   end
end
