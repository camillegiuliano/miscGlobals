projectPath <- "~/LandRCBM"
repos <- c("predictiveecology.r-universe.dev", getOption("repos"))
if (!require("SpaDES.project")){
  Require::Install(c("SpaDES.project", "SpaDES.core", "reproducible"), repos = repos, dependencies = TRUE)
}

library(terra)
library(raster)
library(data.table)

out <- SpaDES.project::setupProject(
  overwrite = FALSE,
  paths = list(projectPath = projectPath,
               inputPath = "~/inputs",
               outputPath = "outputs/tinytestRIA",
               cachePath = "cache"),
  options = options(spades.moduleCodeChecks = FALSE,
                    spades.recoveryMode = FALSE),
  times = list(start = 2000, end = 2002),
  modules = c(
    "PredictiveEcology/Biomass_speciesFactorial@development",
    "PredictiveEcology/Biomass_borealDataPrep@development",
    "PredictiveEcology/Biomass_speciesParameters@development",
    "PredictiveEcology/CBM_defaults@development",
    "camillegiuliano/LandRCBM_partialDisturbance@main",
    "PredictiveEcology/Biomass_yieldTables@main",
    "PredictiveEcology/Biomass_core@development",
    "PredictiveEcology/CBM_dataPrep@development",
    "PredictiveEcology/LandRCBM_split3pools@main",
    "PredictiveEcology/CBM_core@development"
  ),
  packages = c("googledrive", 'RCurl', 'XML', "stars", "httr2"),
  useGit = F,
  functions = "LandRCBM/R/getRIA.R",
  # Study area is RIA
  studyArea = {
    reproducible::prepInputs(
      url = "https://drive.google.com/file/d/1LxacDOobTrRUppamkGgVAUFIxNT4iiHU/view?usp=sharing",
      destinationPath = "inputs",
      fun = getRIA,
      overwrite = TRUE
    )|> sf::st_crop(c(xmin = 1018000, xmax = 1020000, ymin = 1200000, ymax = 1202000))
  },
  studyArea_biomassParam = studyArea,
  rasterToMatch = {
    sa <- terra::vect(studyArea)
    targetCRS <- terra::crs(sa)
    rtm <- terra::rast(sa, res = c(250, 250))
    terra::crs(rtm) <- targetCRS
    rtm[] <- 1
    rtm <- terra::mask(rtm, sa)
    rtm
  },
  masterRaster = {
    masterRaster = rasterToMatch
    masterRaster
  },
  sppEquiv = {
    speciesInStudy <- LandR::speciesInStudyArea(studyArea,
                                                dPath = "~/inputs")
    species <- LandR::equivalentName(speciesInStudy$speciesList, df = LandR::sppEquivalencies_CA, "LandR")
    sppEquiv <- LandR::sppEquivalencies_CA[LandR %in% species]
    sppEquiv <- sppEquiv[KNN != "" & LANDIS_traits != ""] #avoid a bug with shore pine
  },
  params = list(
    .globals = list(
      dataYear = 2010,
      .plots = c("png"),
      .plotInterval = 10,
      sppEquivCol = 'LandR',
      .studyAreaName = "RIA"
    ),
    Biomass_core = list(.plots = NA),
    Biomass_borealDataPrep = list(
      .studyAreaName = "RIA",
      subsetDataBiomassModel = 50
    ),
    Biomass_yieldTables = list(
      moduleNameAndBranch = "PredictiveEcology/Biomass_core@development",
      maxAge = 200,
      .plots = "png",
      .useCache = "generateData"
    ),
    Biomass_speciesParameters = list(
      .plots = "png",
      standAgesForFitting = c(0, 110),
      .useCache = c(".inputObjects", "init"),
      speciesFittingApproach = "focal"
    ),
    CBM_core = list(
      skipPrepareCBMvars = TRUE
    )
  ),
  
  ##### manual inputs #####
  
  partialDistTable = data.table(
    speciesCode = "Pice_eng_gla",
    ageMin      = 30L,
    ageMax      = 100L,
    distYear    = 2001L),
  
  ## uncomment below if you want to apply the disturbance to a smaller area within the study area
  ## current crop is exactly the study area, you will need to set it to something smaller within that extent.
  #,
  # partialDistLoc = studyArea |> sf::st_crop(c(xmin = 1018000, xmax = 1020000, ymin = 1200000, ymax = 1202000)),
  
  objects = list(
    standAgeMap = reproducible::postProcess(
      LandR::prepInputsStandAgeMap(
        dataSource = "SCANFI",
        dataYear = 2010,
        destinationPath = "~/inputs",
        rasterToMatch = rasterToMatch,
        overwrite = TRUE
      ),
      rasterToMatch = rasterToMatch
    )
  )
)

out$loadOrder <- unlist(out$modules)

initOut <- SpaDES.core::simInit2(out)
simOut <- SpaDES.core::spades(initOut)
