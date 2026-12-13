#import "HomeReader.h"
#import "HomePicture.h"

@implementation SGRHomePicture

+ (instancetype)readContent:(UIView *)cell {
    SGRHomeSectionInfo *info = [SGRHomeSectionReader read:cell];
    if (!info) return nil;
    SGRHomePicture *picture = [[SGRHomePicture alloc] initWithFrame:CGRectZero];
    picture.kind = info.kind;
    picture.sectionID = info.sectionID;
    picture.key = info.key;
    picture.label = info.title;
    // A section whose heading has not been drawn yet has nothing to show but its root.
    picture.placeholder = info.title.length == 0;
    picture.userInteractionEnabled = NO;
    return picture;
}

+ (NSString *)keyOfSectionID:(NSString *)sectionID {
    return [SGRHomeSectionReader keyOfSectionID:sectionID];
}

+ (NSString *)artistOfCard:(UIView *)card {
    return [SGRHomeSectionReader artistOfCard:card];
}

@end
