/// <summary>
/// Structure contenant les kernels Scharr X et Y pour la détection d'edges.
/// Les opérateurs Scharr sont des dérivatives discrètes optimisées pour l'edge detection.
/// Ils pondèrent plus fortement le pixel central (10 vs 3) pour une meilleure stabilité.
/// </summary>
struct ScharrOperators
{
    float3x3 x;
    float3x3 y;
};

//===============================================
//         Scarr X      ||      Scarr Y
//                      ||
//      -3, 0, 3        ||     -3, -10, -3
//      -10, 0, 10      ||      0, 0, 0
//      -3, 0, 3        ||      3, 10, 3
//                      ||
//===============================================

/// <summary>
/// Initialise les kernels Scharr pour la détection de gradients en X et Y.
/// Retourne une structure ScharrOperators pré-remplie avec les coefficients.
/// </summary>
/// <returns>ScharrOperators contenant les matrices 3x3 pour Gx et Gy</returns>
ScharrOperators GetEdgeDetectionKernels()
{
    ScharrOperators kernels;
    // Kernel X: détecte les changements horizontaux
    kernels.x = float3x3(-3,-10,-3,0,0,0,3,10,3);
    // Kernel Y: détecte les changements verticaux
    kernels.y = float3x3(-3,0,3,-10,0,10,-3,0,3);
    return kernels;
}

/// <summary>
/// Effectue une convolution 3x3 Scharr sur la profondeur de la scène.
/// Détecte les contours basés sur les discontinuités de profondeur (objets séparés, step, falaises).
/// Utilise une boucle 3x3 pour calculer les gradients Gx et Gy, puis combine en magnitude.
/// </summary>
/// <param name="screenUV">Coordonnées UV de l'écran (0-1)</param>
/// <param name="px">Taille d'un pixel en UV (1.0 / resolution)</param>
/// <param name="outlines">Output: magnitude du gradient depth, ou 0 si mode binaire activé</param>
/// <param name="edgeMode">0 = gradient lissé (0-1), 1 = step binaire (0 ou 1)</param>
/// <param name="edgeThreshold">Seuil pour la binarisation (mode step), ou sensibilité du gradient</param>
void DepthBasedOutlines_float(float2 screenUV, float2 px, float edgeMode, float edgeThreshold, out float outlines)
{
    outlines = 0;
    #if defined(UNITY_DECLARE_DEPTH_TEXTURE_INCLUDED)
    
    ScharrOperators kernels = GetEdgeDetectionKernels();
    
    float gx = 0;  // Gradient horizontal
    float gy = 0;  // Gradient vertical
    
    // Boucle 3x3 : parcourt les 9 pixels (8 + centre, qu'on skip)
    for (int i = -1; i <= 1; ++i)
        for (int j = -1; j <= 1; ++j)
        {
            // Skip le pixel central (pas d'info sans comparaison)
            if (i == 0 && j == 0) continue;
            
            // Offset en UV relatif au pixel courant
            float2 offset = float2(i, j) * px;
            
            // Sample la profondeur à cet offset
            float d = SampleSceneDepth(screenUV + offset);
            
            // Accumule la convolution avec les kernels Scharr
            gx += d * kernels.x[i + 1][j + 1];
            gy += d * kernels.y[i + 1][j + 1];
        }
    
    // Calcule la magnitude du gradient: sqrt(gx² + gy²)
    float g = sqrt(gx * gx + gy * gy);
    
    // Deux modes d'output:
    // edgeMode = 0: gradient lissé (valeur continue 0-1)
    // edgeMode = 1: step binaire (0 ou 1)
    outlines = (edgeMode < 0.5) ? saturate(g * edgeThreshold) : step(edgeThreshold, g);
    
    #endif
}

/// <summary>
/// Effectue une convolution 3x3 Scharr sur les normales de la scène.
/// Détecte les contours basés sur les changements d'orientation (edge loops, silhouettes lisses).
/// Plus stable que depth pour les surfaces courbes, mais peut créer des artifacts sur les normales encodées.
/// </summary>
/// <param name="screenUV">Coordonnées UV de l'écran (0-1)</param>
/// <param name="px">Taille d'un pixel en UV (1.0 / resolution)</param>
/// <param name="outlines">Output: magnitude du gradient normal, ou 0 si mode binaire activé</param>
/// <param name="edgeMode">0 = gradient lissé (0-1), 1 = step binaire (0 ou 1)</param>
/// <param name="edgeThreshold">Seuil pour la binarisation (mode step), ou sensibilité du gradient</param>
void NormalBasedOutlines_float(float2 screenUV, float2 px, float edgeMode, float edgeThreshold, out float outlines)
{
    outlines = 0;
    
    #if defined(UNITY_DECLARE_NORMALS_TEXTURE_INCLUDED)
    
    ScharrOperators kernels = GetEdgeDetectionKernels();
    
    float gx = 0;  // Gradient horizontal (normal difference)
    float gy = 0;  // Gradient vertical (normal difference)
    
    // Sample la normale du pixel central
    float3 cn = SampleSceneNormals(screenUV);
    
    // Boucle 3x3 : parcourt les 9 pixels (8 voisins + centre)
    for (int i = -1; i <= 1; ++i)
        for (int j = -1; j <= 1; ++j)
        {
            // Skip le pixel central (la différence d'une normale avec elle-même = 0)
            if (i == 0 && j == 0) continue;
            
            // Offset en UV relatif au pixel courant
            float2 offset = float2(i, j) * px;
            
            // Sample la normale à cet offset
            float3 n = SampleSceneNormals(screenUV + offset);
            
            // Dot product mesure la similarité entre les deux normales
            // dot = 1 : normales identiques (pas d'edge)
            // dot = 0 : normales perpendiculaires (edge net)
            // dot = -1 : normales inversées (edge maximal)
            // (1 - dot) donne une valeur 0-2 qui est 0 pour les normales similaires
            float dp = dot(cn, n);
            
            // Accumule la convolution avec les kernels Scharr
            gx += dp * kernels.x[i + 1][j + 1];
            gy += dp * kernels.y[i + 1][j + 1];
        }
    
    // Calcule la magnitude du gradient: sqrt(gx² + gy²)
    float g = sqrt(gx * gx + gy * gy);
    
    // Deux modes d'output:
    // edgeMode = 0: gradient lissé (valeur continue 0-1)
    // edgeMode = 1: step binaire (0 ou 1)
    outlines = (edgeMode < 0.5) ? saturate(g * edgeThreshold) : step(edgeThreshold, g);
    
    #endif
}
