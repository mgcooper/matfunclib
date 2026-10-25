function [colors] = defaultcolors(N, opts)
   %DEFAULTCOLORS Return ordinary or explicitly requested distinct RGB colors.
   %
   %  COLORS = DEFAULTCOLORS(N) returns N rows, repeating the current root axes
   %  color order followed by fourteen fixed colors. N must be a finite, real,
   %  nonnegative integer scalar. DEFAULTCOLORS() returns 21 rows;
   %  DEFAULTCOLORS([]) returns the complete order and DEFAULTCOLORS(0) returns
   %  a 0-by-3 array. Invalid counts raise
   %  matfunclib:defaultcolors:invalidCount.
   %
   %  DEFAULTCOLORS(N, palette="distinguishable") requires a nonempty count.
   %  For positive N, put libplot/distinguishable_colors on the MATLAB path.
   %  That optional folder provides makedistinguishablecolors,
   %  distinguishable_colors and colorspace. The provider uses Image Processing
   %  Toolbox conversion when available, or colorspace otherwise, against a
   %  white background. Missing providers raise
   %  matfunclib:defaultcolors:missingProvider. Zero needs no optional provider.
   %
   %  Ordinary dependency scans omit this dynamic optional feature. Consumers
   %  that use it must include the optional folder and its license explicitly.
   %
   % See also: distinguishable_colors

   arguments
      N = 21
      opts.palette string { ...
         mustBeMember(opts.palette, ["default", "distinguishable"])} = "default"
   end

   % Validate before indexing or dispatch so both palettes share the domain.
   emptyCount = isnumeric(N) && isreal(N) && isempty(N);
   validCount = isnumeric(N) && isreal(N) && isscalar(N) && ...
      isfinite(N) && N >= 0 && N == fix(N);
   if ~(validCount || (emptyCount && opts.palette == "default"))
      error('matfunclib:defaultcolors:invalidCount', ...
         ['N must be a finite, real, nonnegative integer scalar. ' ...
         'An empty numeric count is allowed only for the default palette.']);
   end

   % An empty result must not require an optional provider or graphics lookup.
   if ~isempty(N) && N == 0
      colors = zeros(0, 3);
      return
   end

   switch char(opts.palette)
      case 'default'
         colors = get(groot, 'defaultaxescolororder');
      case 'distinguishable'
         % Derive this explicit optional entry at runtime to keep ordinary
         % static dependency collection independent of its providers.
         providerName = "make" + opts.palette + "colors";
         if isempty(which(providerName))
            error('matfunclib:defaultcolors:missingProvider', ...
               ['The distinguishable palette requires %s from ' ...
               'libplot/distinguishable_colors on the MATLAB path.'], ...
               providerName);
         end
         provider = str2func(providerName);
         colors = provider(N);
         return
   end

   % Preserve the existing extension after the current theme's root order.
   newcolors = [
      0.25 0.80 0.54      % turquoise
      0.76 0.00 0.47      % magenta
      0.83 0.14 0.14
      1.00 0.54 0.00
      0.47 0.25 0.80];

   colors = [colors; newcolors]; % Twelve rows with a seven-row root order.

   % add the first nine colors from distinguishable colors
   colors = [colors;
      0	0	1
      1	0	0
      0	1	0
      0	0	0.172413793103448
      1	0.103448275862069	0.724137931034483
      1	0.827586206896552	0
      0	0.344827586206897	0
      0.517241379310345	0.517241379310345	1
      0.620689655172414	0.310344827586207	0.275862068965517]; % Usually 21 rows.

   % Repeat the assembled order, including custom root orders of other sizes.
   if ~isempty(N)
      indices = mod(0:double(N)-1, size(colors, 1)) + 1;
      colors = colors(indices, :);
   end
end
